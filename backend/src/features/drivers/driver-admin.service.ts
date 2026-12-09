import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { EventEmitter2 } from '@nestjs/event-emitter';
import {
  DriverRankChangeReason,
  DriverStatus,
  DriverTier,
  Role,
} from '@prisma/client';
import { DriverErrors } from 'src/common/constants/response.constants';
import {
  AuditLogCreatedEvent,
  DriverApprovedEvent,
  DriverRankUpdatedEvent,
  DriverStatusChangedEvent,
} from 'src/common/events';
import { EVENTS } from 'src/common/events/event-names';
import type { JwtAccessPayload } from 'src/common/interfaces/jwt-payload.interface';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { SocketService } from '../../infrastructure/socket/socket.service';
import { SessionRevocationService } from '../auth/session-revocation.service';
import { ensureDriverManagerRecord } from '../../common/drivers/driver-manager-auth.helper';
import { createScheduledDriverShift } from '../../common/drivers/driver-shift.helper';
import { DriverTrackingService } from '../location/driver-tracking.service';
import { DriverBreaksService } from './driver-breaks.service';
import { requireDriverById } from './driver-lookup.helper';
import { DriverManagersService } from './driver-managers.service';
import { DriversRepository } from './drivers.repository';
import {
  AdminCreateDriverDto,
  AdminUpdateDriverDto,
  CreateDriverShiftDto,
  QueryDriversDto,
} from './dto/driver.dto';
import { DriverRankingRepository } from './ranking/driver-ranking.repository';

@Injectable()
export class DriverAdminService {
  private readonly logger = new Logger(DriverAdminService.name);
  private readonly revocation: SessionRevocationService;

  constructor(
    private readonly driversRepository: DriversRepository,
    private readonly prisma: PrismaService,
    private readonly driverManagersService: DriverManagersService,
    private readonly driverTracking: DriverTrackingService,
    private readonly driverBreaksService: DriverBreaksService,
    private readonly eventEmitter: EventEmitter2,
    @Optional()
    private readonly driverRankingRepository?: DriverRankingRepository,
    @Optional()
    redis?: RedisService,
    @Optional()
    socketService?: SocketService,
    @Optional()
    config?: ConfigService,
    @Optional()
    sessionRevocation?: SessionRevocationService,
  ) {
    this.revocation =
      sessionRevocation ??
      new SessionRevocationService(prisma, redis, socketService, config);
  }

  private revokeDriverAuthSessions(userId: string): Promise<number> {
    return this.revocation.revokeUserSessions(userId);
  }

  async adminCreateDriver(
    userId: string,
    adminId: string,
    dto: AdminCreateDriverDto,
  ) {
    const existing = await this.driversRepository.findByUserId(userId);
    if (existing) throw new ConflictException(DriverErrors.PROFILE_EXISTS);

    const driver = await this.driversRepository.create({
      userId,
      name: dto.name,
      nationalId: dto.nationalId ?? null,
      licenseNumber: dto.licenseNumber ?? null,
      vehicleType: dto.vehicleType ?? 'MOTORCYCLE',
      vehiclePlate: dto.vehiclePlate ?? null,
    });

    if (dto.status || dto.tier || dto.isApproved !== undefined) {
      const updateData: any = {
        status: dto.status ?? DriverStatus.OFFLINE,
        tier: dto.tier ?? DriverTier.SILVER,
      };

      if (dto.isApproved !== undefined) {
        updateData.isApproved = dto.isApproved;
        if (dto.isApproved) {
          updateData.approvedAt = new Date();
          updateData.approvedById = adminId;
        }
      }

      await this.driversRepository.update(driver.id, updateData);
    }

    if (dto.driverManagerUserId) {
      const dm = await this.ensureManagerRecord(dto.driverManagerUserId);
      if (dm) {
        await this.prisma.driverManagerAssignment.create({
          data: {
            driverManagerId: dm.id,
            driverId: driver.id,
          },
        });
      }
    }

    this.logAdminAction(adminId, 'CREATE', 'Driver', driver.id, null, dto);

    this.logger.log(`Admin ${adminId} created driver ${driver.id}`);
    return this.driversRepository.findById(driver.id);
  }

  async adminUpdateDriver(
    driverId: string,
    adminId: string,
    dto: AdminUpdateDriverDto,
  ) {
    const driver = await requireDriverById(this.driversRepository, driverId);

    const actor = await this.prisma.user.findUnique({
      where: { id: adminId },
      select: { role: true },
    });
    if (actor?.role === Role.DRIVER_MANAGER) {
      await this.driverManagersService.assertManagesDriver(adminId, driverId);
    }

    if (dto.status === DriverStatus.ON_BREAK) {
      throw new BadRequestException(DriverErrors.BREAK_USE_ENDPOINTS);
    }

    const requestedTier = dto.tier;
    const tierChangeRequested =
      requestedTier !== undefined && requestedTier !== driver.tier;
    const overrideReason =
      typeof dto.tierOverrideReason === 'string'
        ? dto.tierOverrideReason.trim()
        : '';

    // Validate before mutating breaks or manager assignments so failures cause zero partial side effects.
    if (tierChangeRequested && !overrideReason) {
      throw new BadRequestException(DriverErrors.RANK_OVERRIDE_REASON_REQUIRED);
    }

    const oldValues = { ...driver };

    if (dto.status !== undefined && driver.status === DriverStatus.ON_BREAK) {
      const openBreak = await this.driversRepository.findActiveBreak(driverId);
      if (openBreak) {
        await this.driverBreaksService.finishBreak(openBreak.id, false);
      }
    }

    const updateData: any = {};
    if (dto.name !== undefined) updateData.name = dto.name;
    if (dto.nationalId !== undefined) updateData.nationalId = dto.nationalId;
    if (dto.licenseNumber !== undefined) {
      updateData.licenseNumber = dto.licenseNumber;
    }
    if (dto.vehicleType !== undefined) updateData.vehicleType = dto.vehicleType;
    if (dto.vehiclePlate !== undefined) {
      updateData.vehiclePlate = dto.vehiclePlate;
    }
    if (dto.status !== undefined) updateData.status = dto.status;

    if (dto.isApproved !== undefined) {
      updateData.isApproved = dto.isApproved;
      if (dto.isApproved) {
        updateData.approvedAt = new Date();
        updateData.approvedById = adminId;
      }
    }

    if (dto.driverManagerUserId !== undefined) {
      if (!dto.driverManagerUserId) {
        await this.prisma.driverManagerAssignment.deleteMany({
          where: { driverId },
        });
      } else {
        const dm = await this.ensureManagerRecord(dto.driverManagerUserId);
        if (dm) {
          await this.prisma.driverManagerAssignment.upsert({
            where: { driverId },
            create: {
              driverId,
              driverManagerId: dm.id,
            },
            update: {
              driverManagerId: dm.id,
            },
          });
        }
      }
    }

    let appliedPreviousTier: DriverTier = driver.tier;
    let appliedTierChange = false;

    if (tierChangeRequested && requestedTier) {
      const rankingRepo =
        this.driverRankingRepository ?? new DriverRankingRepository(this.prisma);
      const overrideResult = await this.prisma.$transaction((tx) =>
        rankingRepo.applyManualTierOverrideInTx(tx, {
          driverId,
          newTier: requestedTier,
          adminUserId: adminId,
          reason: overrideReason,
          extraDriverUpdateData: updateData,
          fallbackDriver: {
            id: driver.id,
            userId: driver.userId,
            tier: driver.tier,
          },
        }),
      );

      appliedPreviousTier = overrideResult.previousTier;
      appliedTierChange = overrideResult.tierChanged;

      if (appliedTierChange) {
        this.eventEmitter.emit(
          EVENTS.DRIVER_RANK_UPDATED,
          new DriverRankUpdatedEvent(
            driverId,
            driver.userId,
            appliedPreviousTier,
            requestedTier,
            null,
            null,
            DriverRankChangeReason.ADMIN_OVERRIDE,
            overrideReason,
          ),
        );
      }
    } else {
      await this.driversRepository.update(driverId, updateData);
    }

    if (
      dto.isApproved === false ||
      dto.status === DriverStatus.OFFLINE ||
      dto.status === DriverStatus.SUSPENDED
    ) {
      if (typeof this.driverTracking?.evictDriverPresence === 'function') {
        await this.driverTracking.evictDriverPresence(driverId, driver.userId);
      } else if (
        typeof this.driverTracking?.removeDriverLocation === 'function'
      ) {
        await this.driverTracking.removeDriverLocation(driverId);
      }
    }

    if (dto.isApproved === false) {
      await this.revokeDriverAuthSessions(driver.userId);
    }

    if (dto.status !== undefined && dto.status !== driver.status) {
      this.eventEmitter.emit(
        EVENTS.DRIVER_STATUS_CHANGED,
        new DriverStatusChangedEvent(
          driverId,
          driver.userId,
          driver.status,
          dto.status,
        ),
      );
    }

    if (
      driver.isApproved === false &&
      dto.isApproved === true &&
      driver.userId
    ) {
      this.eventEmitter?.emit?.(
        EVENTS.DRIVER_APPROVED,
        new DriverApprovedEvent(driverId, driver.userId, adminId),
      );
    }

    this.logAdminAction(
      adminId,
      'UPDATE',
      'Driver',
      driverId,
      oldValues,
      appliedTierChange
        ? { ...updateData, tier: requestedTier, overrideReason }
        : updateData,
    );

    this.logger.log(`Admin ${adminId} updated driver ${driverId}`);
    return this.driversRepository.findById(driverId);
  }

  async adminFindAll(dto: QueryDriversDto, actor?: JwtAccessPayload) {
    let allowedDriverIds: string[] | undefined;
    if (actor?.role === Role.DRIVER_MANAGER) {
      allowedDriverIds = await this.driverManagersService.getManagedDriverIds(
        actor.sub,
      );
    }

    const result = await this.driversRepository.findAll({
      status: dto.status,
      search: dto.search,
      zoneId: dto.zoneId,
      driverIds: allowedDriverIds,
      page: dto.page ?? 1,
      limit: dto.limit ?? 20,
    });

    const ids = (result.drivers as any[]).map((d) => d.id);
    const [liveMap, persistedMap] = await Promise.all([
      this.driverTracking.getLiveDriverLocations(ids),
      this.driverTracking.getPersistedDriverLocations(ids),
    ]);

    return {
      ...result,
      drivers: (result.drivers as any[]).map((d) => {
        const { managerAssignment, ...rest } = d;
        delete rest.lastLocation;
        const liveInfo = liveMap.get(d.id);
        const persistedInfo = persistedMap.get(d.id);
        const loc = liveInfo
          ? { lng: liveInfo.lng, lat: liveInfo.lat }
          : (persistedInfo ?? null);
        return {
          ...rest,
          avatar: rest.avatar ?? rest.user?.avatar ?? null,
          driverManager: managerAssignment?.driverManager
            ? {
                id: managerAssignment.driverManager.id,
                userId: managerAssignment.driverManager.userId,
                name: managerAssignment.driverManager.user?.name,
                phone: managerAssignment.driverManager.user?.phone,
                avatar: managerAssignment.driverManager.user?.avatar ?? null,
              }
            : null,
          location: loc ? [loc.lng, loc.lat] : null,
          locationIsLive: liveInfo?.isFresh ?? false,
        };
      }),
    };
  }

  async adminGetDriverLocation(driverId: string, actor?: JwtAccessPayload) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await requireDriverById(this.driversRepository, driverId);

    const [location, activeOrder] = await Promise.all([
      this.driverTracking.getDriverLocationWithState(driverId),
      this.driverTracking.getDriverActiveOrder(driverId),
    ]);

    return {
      driverId: driver.id,
      status: driver.status,
      latitude: location?.lat ?? null,
      longitude: location?.lng ?? null,
      isLive: location?.isLive ?? false,
      activeOrderId:
        activeOrder?.orderId ??
        (await this.driversRepository.findActiveOrderForDriver(driverId))?.id ??
        null,
    };
  }

  async adminFindOne(driverId: string, actor?: JwtAccessPayload) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await this.driversRepository.findOneAdmin(driverId);
    if (!driver) throw new NotFoundException(DriverErrors.PROFILE_NOT_FOUND);

    if (actor?.role === Role.DRIVER_MANAGER) {
      return {
        ...driver,
        nationalId: driver.nationalId
          ? '***' + driver.nationalId.slice(-4)
          : null,
        licenseNumber: driver.licenseNumber
          ? '***' + driver.licenseNumber.slice(-4)
          : null,
      };
    }
    return driver;
  }

  async adminSuspend(driverId: string, actor?: JwtAccessPayload) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await requireDriverById(this.driversRepository, driverId);

    if (typeof this.driverTracking?.evictDriverPresence === 'function') {
      await this.driverTracking.evictDriverPresence(driver.id, driver.userId);
    } else {
      await this.driverTracking.removeDriverLocation(driver.id);
    }

    const openBreak = await this.driversRepository.findActiveBreak(driverId);
    if (openBreak) {
      await this.driverBreaksService.finishBreak(openBreak.id, false);
    }
    const pendingBreak =
      await this.driversRepository.findPendingBreak(driverId);
    if (pendingBreak) {
      await this.driversRepository.cancelBreak(pendingBreak.id);
    }

    const result = await this.driversRepository.updateStatus(
      driverId,
      DriverStatus.SUSPENDED,
    );

    this.eventEmitter.emit(
      EVENTS.DRIVER_STATUS_CHANGED,
      new DriverStatusChangedEvent(
        driver.id,
        driver.userId,
        driver.status,
        DriverStatus.SUSPENDED,
      ),
    );

    return result;
  }

  async adminUnsuspend(driverId: string, actor?: JwtAccessPayload) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await requireDriverById(this.driversRepository, driverId);
    const result = await this.driversRepository.updateStatus(
      driverId,
      DriverStatus.OFFLINE,
    );

    this.eventEmitter.emit(
      EVENTS.DRIVER_STATUS_CHANGED,
      new DriverStatusChangedEvent(
        driver.id,
        driver.userId,
        driver.status,
        DriverStatus.OFFLINE,
      ),
    );

    return result;
  }

  async adminCreateShift(
    driverId: string,
    dto: CreateDriverShiftDto,
    actor?: JwtAccessPayload,
  ) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await requireDriverById(this.driversRepository, driverId);
    return createScheduledDriverShift(this.driversRepository, driver.id, dto);
  }

  async adminGetShifts(driverId: string, actor?: JwtAccessPayload) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await requireDriverById(this.driversRepository, driverId);
    return this.driversRepository.findShiftsByDriver(driver.id);
  }

  async adminGetBreaks(driverId: string, actor?: JwtAccessPayload) {
    await this.assertManagedIfManager(driverId, actor);
    const driver = await requireDriverById(this.driversRepository, driverId);
    return this.driversRepository.findBreaksByDriver(driver.id, 50);
  }

  private async assertManagedIfManager(
    driverId: string,
    actor?: JwtAccessPayload,
  ): Promise<void> {
    if (actor?.role === Role.DRIVER_MANAGER) {
      await this.driverManagersService.assertManagesDriver(actor.sub, driverId);
    }
  }

  private async ensureManagerRecord(managerUserId: string) {
    return ensureDriverManagerRecord(this.prisma, managerUserId);
  }

  private logAdminAction(
    adminId: string,
    actionType: string,
    entityType: string,
    entityId: string,
    oldValues: unknown,
    newValues: unknown,
  ) {
    try {
      this.eventEmitter.emit(
        EVENTS.AUDIT_LOG_CREATED,
        new AuditLogCreatedEvent(
          adminId,
          null,
          null,
          actionType,
          `${actionType}_DRIVER_PROFILE`,
          entityType,
          entityId,
          newValues,
          oldValues,
        ),
      );
    } catch (e) {
      this.logger.error('Failed to log admin action', e);
    }
  }
}
