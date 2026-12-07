import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { DriverShiftStatus, DriverStatus } from '@prisma/client';
import { DriverErrors } from 'src/common/constants/response.constants';
import {
  createScheduledDriverShift,
  resolveShiftEarlyStartMinutes,
  resolveShiftEarlyStartWindowMs,
} from 'src/common/drivers/driver-shift.helper';
import { DriverStatusChangedEvent } from 'src/common/events';
import { EVENTS } from 'src/common/events/event-names';
import { StorageService } from '../../infrastructure/storage/storage.service';
import { DriverTrackingService } from '../location/driver-tracking.service';
import { LocationRepository } from '../location/location.repository';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import { DriverBreaksService } from './driver-breaks.service';
import { requireDriverByUserId } from './driver-lookup.helper';
import { DriversRepository } from './drivers.repository';
import { CreateDriverShiftDto } from './dto/driver.dto';

@Injectable()
export class DriverShiftExecutionService {
  private readonly logger = new Logger(DriverShiftExecutionService.name);

  constructor(
    private readonly driversRepository: DriversRepository,
    private readonly storage: StorageService,
    private readonly locationRepository: LocationRepository,
    private readonly driverTracking: DriverTrackingService,
    private readonly driverBreaksService: DriverBreaksService,
    private readonly eventEmitter: EventEmitter2,
    @Optional() private readonly platformSettings?: PlatformSettingsService,
  ) {}

  async createShift(userId: string, dto: CreateDriverShiftDto) {
    const driver = await requireDriverByUserId(this.driversRepository, userId);
    return createScheduledDriverShift(this.driversRepository, driver.id, dto);
  }

  async getMyShifts(userId: string) {
    const driver = await requireDriverByUserId(this.driversRepository, userId);
    return this.driversRepository.findShiftsByDriver(driver.id);
  }

  async deleteMyShift(userId: string) {
    await requireDriverByUserId(this.driversRepository, userId);
    throw new BadRequestException(DriverErrors.CANNOT_CANCEL_ASSIGNED_SHIFT);
  }

  async startShift(
    userId: string,
    shiftId: string,
    file?: Express.Multer.File,
    latitude?: number,
    longitude?: number,
  ) {
    const driver = await requireDriverByUserId(this.driversRepository, userId);
    if (driver.status === DriverStatus.SUSPENDED) {
      throw new ForbiddenException(DriverErrors.ACCOUNT_SUSPENDED);
    }
    if (!driver.isApproved) {
      throw new ForbiddenException(DriverErrors.NOT_APPROVED);
    }
    if (
      typeof this.driversRepository.countActiveMobileWallets === 'function' &&
      (await this.driversRepository.countActiveMobileWallets(driver.id)) === 0
    ) {
      throw new BadRequestException(DriverErrors.MOBILE_WALLET_REQUIRED);
    }
    const shift = await this.driversRepository.findShiftById(
      shiftId,
      driver.id,
    );

    if (!shift) throw new NotFoundException(DriverErrors.SHIFT_NOT_FOUND);
    if (shift.status !== DriverShiftStatus.SCHEDULED) {
      throw new BadRequestException(DriverErrors.SHIFT_NOT_SCHEDULED);
    }

    const now = new Date();
    const settings = this.platformSettings
      ? await this.platformSettings.getSettings()
      : null;
    const earlyStartMinutes = resolveShiftEarlyStartMinutes(
      settings?.driverShiftEarlyStartMinutes,
    );
    const earlyStartWindowMs = resolveShiftEarlyStartWindowMs(
      settings?.driverShiftEarlyStartMinutes,
    );
    if (
      shift.startTime &&
      now.getTime() < shift.startTime.getTime() - earlyStartWindowMs
    ) {
      const earliestStartAt = new Date(
        shift.startTime.getTime() - earlyStartWindowMs,
      );
      throw new BadRequestException({
        message: DriverErrors.SHIFT_TOO_EARLY,
        errors: {
          earliestStartAt: [earliestStartAt.toISOString()],
          earlyStartMinutes: [String(earlyStartMinutes)],
          shiftStartTime: [shift.startTime.toISOString()],
        },
      });
    }
    if (shift.endTime && now.getTime() > shift.endTime.getTime()) {
      throw new BadRequestException(DriverErrors.SHIFT_ALREADY_ENDED);
    }

    if (!file) {
      throw new BadRequestException(DriverErrors.START_PHOTO_REQUIRED);
    }

    if (shift.zoneId) {
      if (latitude == null || longitude == null) {
        throw new BadRequestException(DriverErrors.NOT_IN_SHIFT_ZONE);
      }
      const insideZone = await this.locationRepository.isPointInZone(
        shift.zoneId,
        longitude,
        latitude,
      );
      if (!insideZone) {
        throw new BadRequestException(DriverErrors.NOT_IN_SHIFT_ZONE);
      }
    }

    const photoUrl = await this.storage.upload(file, 'drivers/shift-starts');

    let startedShift;
    try {
      startedShift = await this.driversRepository.startShiftSafely(
        shiftId,
        driver.id,
        photoUrl,
      );

      if (!startedShift) {
        throw new BadRequestException(DriverErrors.SHIFT_NOT_SCHEDULED);
      }
    } catch (error) {
      await this.storage.delete(photoUrl).catch(() => null);
      const errMsg = (error as Error)?.message;
      if (
        errMsg === DriverErrors.ACTIVE_SHIFT_EXISTS ||
        errMsg === 'ACTIVE_SHIFT_EXISTS'
      ) {
        throw new BadRequestException(DriverErrors.ACTIVE_SHIFT_EXISTS);
      }
      throw error;
    }

    // Late start (> configured driverShiftGraceMinutes after scheduled start) is preserved
    // in `actualStart` and scored by the scheduled weekly ranking evaluation rather than
    // blocking shift start or mutating tier immediately.
    if (
      startedShift &&
      !('startPhotoUrl' in startedShift && startedShift.startPhotoUrl) &&
      typeof this.driversRepository.updateShift === 'function'
    ) {
      await this.driversRepository
        .updateShift(shiftId, { startPhotoUrl: photoUrl })
        .catch((e: unknown) =>
          this.logger.error(
            `Failed to save shift start photo: ${e instanceof Error ? e.message : String(e)}`,
          ),
        );
    }

    const fresh = await this.driversRepository.findById(driver.id);
    if (fresh && fresh.status === DriverStatus.OFFLINE) {
      await this.driversRepository.updateStatus(driver.id, DriverStatus.ONLINE);
      this.eventEmitter.emit(
        EVENTS.DRIVER_STATUS_CHANGED,
        new DriverStatusChangedEvent(
          driver.id,
          userId,
          DriverStatus.OFFLINE,
          DriverStatus.ONLINE,
          'Shift started.',
        ),
      );
    }

    if (
      typeof latitude === 'number' &&
      typeof longitude === 'number' &&
      Number.isFinite(latitude) &&
      Number.isFinite(longitude)
    ) {
      await this.driverTracking.trackDriverLocation(
        driver.id,
        longitude,
        latitude,
      );
      await this.driversRepository.updateLastLocation(
        driver.id,
        longitude,
        latitude,
      );
    }

    return startedShift;
  }

  async endShift(userId: string, shiftId: string) {
    const driver = await requireDriverByUserId(this.driversRepository, userId);
    const shift = await this.driversRepository.findShiftById(
      shiftId,
      driver.id,
    );

    if (!shift) throw new NotFoundException(DriverErrors.SHIFT_NOT_FOUND);
    if (shift.status !== DriverShiftStatus.ACTIVE) {
      throw new BadRequestException(DriverErrors.SHIFT_NOT_ACTIVE);
    }
    if (driver.status === DriverStatus.ON_DELIVERY) {
      throw new BadRequestException(DriverErrors.CANNOT_END_WHILE_ON_DELIVERY);
    }

    return this.finalizeShift({
      driverId: driver.id,
      userId,
      shiftId,
      reason: 'Shift ended.',
      throwOnInactive: true,
    });
  }

  async endShiftBySystem(driverId: string, shiftId: string) {
    // Never end a shift while mid-delivery: leave ACTIVE for the next sweep.
    const driverById = await this.driversRepository.findById(driverId);
    if (!driverById || driverById.status === DriverStatus.ON_DELIVERY) {
      return;
    }

    const shift = await this.driversRepository.findShiftById(shiftId, driverId);
    if (!shift || shift.status !== DriverShiftStatus.ACTIVE) {
      return;
    }

    return this.finalizeShift({
      driverId,
      userId: driverById.userId,
      shiftId,
      reason: 'Shift ended by system.',
      throwOnInactive: false,
    });
  }

  private async finalizeShift(params: {
    driverId: string;
    userId: string;
    shiftId: string;
    reason: string;
    throwOnInactive: boolean;
  }) {
    const [totalDeliveries, totalEarnings] = await Promise.all([
      this.driversRepository.countDeliveredOrdersInShift(params.shiftId),
      this.driversRepository.sumShiftEarnings(params.shiftId),
    ]);

    let updatedShift;
    try {
      updatedShift = await this.driversRepository.endShiftSafely(
        params.shiftId,
        {
          status: DriverShiftStatus.COMPLETED,
          actualEnd: new Date(),
          totalDeliveries,
          totalEarnings,
        },
      );
    } catch {
      if (params.throwOnInactive) {
        throw new BadRequestException(DriverErrors.SHIFT_NOT_ACTIVE);
      }
      return undefined;
    }

    const openBreak = await this.driversRepository.findActiveBreak(
      params.driverId,
    );
    if (openBreak) {
      await this.driverBreaksService.finishBreak(openBreak.id, false);
    }
    const pendingBreak = await this.driversRepository.findPendingBreak(
      params.driverId,
    );
    if (pendingBreak) {
      await this.driversRepository.cancelBreak(pendingBreak.id);
    }

    const endedStatus = (await this.driversRepository.findById(params.driverId))
      ?.status;
    // Never overwrite SUSPENDED to OFFLINE when an expired shift closes.
    if (
      endedStatus &&
      endedStatus !== DriverStatus.OFFLINE &&
      endedStatus !== DriverStatus.SUSPENDED
    ) {
      await this.driversRepository.updateStatus(
        params.driverId,
        DriverStatus.OFFLINE,
      );
      const pos = await this.driverTracking.getDriverLocation(params.driverId);
      if (pos) {
        await this.driversRepository.updateLastLocation(
          params.driverId,
          pos.lng,
          pos.lat,
        );
      }
      if (typeof this.driverTracking.evictDriverPresence === 'function') {
        await this.driverTracking.evictDriverPresence(
          params.driverId,
          params.userId,
        );
      } else {
        await this.driverTracking.removeDriverLocation(params.driverId);
      }
      this.eventEmitter.emit(
        EVENTS.DRIVER_STATUS_CHANGED,
        new DriverStatusChangedEvent(
          params.driverId,
          params.userId,
          endedStatus,
          DriverStatus.OFFLINE,
          params.reason,
        ),
      );
    }

    // Official tier updates happen exclusively in the scheduled weekly ranking evaluation.
    return updatedShift;
  }
}
