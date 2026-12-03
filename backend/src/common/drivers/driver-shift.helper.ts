import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
} from '@nestjs/common';
import { DriverStatus } from '@prisma/client';
import { DriverErrors } from '../constants/response.constants';

export const DEFAULT_SHIFT_EARLY_START_MINUTES = 30;
export const SHIFT_EARLY_START_WINDOW_MS =
  DEFAULT_SHIFT_EARLY_START_MINUTES * 60 * 1000;
export const SHIFT_WARNING_WINDOW_MS = 30 * 60 * 1000;

export function resolveShiftEarlyStartMinutes(value?: number | null): number {
  if (typeof value === 'number' && Number.isFinite(value) && value >= 0) {
    return Math.floor(value);
  }
  return DEFAULT_SHIFT_EARLY_START_MINUTES;
}

export function resolveShiftEarlyStartWindowMs(value?: number | null): number {
  return resolveShiftEarlyStartMinutes(value) * 60 * 1000;
}

export interface ShiftEligibilityDriverSnapshot {
  deletedAt?: Date | null;
  status?: DriverStatus | string | null;
  isApproved?: boolean | null;
  hasUnpaidCommission?: boolean | null;
}

export function isDriverEligibleForShiftBooking(
  driver: ShiftEligibilityDriverSnapshot | null | undefined,
): boolean {
  if (!driver) return false;
  if (driver.deletedAt != null || driver.status === DriverStatus.SUSPENDED) {
    return false;
  }
  if (driver.isApproved === false) {
    return false;
  }
  if (driver.hasUnpaidCommission === true) {
    return false;
  }
  return true;
}

export function assertDriverEligibleForShiftBooking(
  driver: ShiftEligibilityDriverSnapshot,
): void {
  if (driver.deletedAt != null || driver.status === DriverStatus.SUSPENDED) {
    throw new ForbiddenException(DriverErrors.ACCOUNT_SUSPENDED);
  }
  if (driver.isApproved === false) {
    throw new ForbiddenException(DriverErrors.NOT_APPROVED);
  }
  if (driver.hasUnpaidCommission === true) {
    throw new BadRequestException(DriverErrors.ACCOUNT_SUSPENDED);
  }
}

export interface ScheduledShiftRepositoryPort<T = unknown> {
  findOverlappingShift(
    driverId: string,
    startTime: Date,
    endTime: Date,
  ): Promise<unknown>;
  createShift(data: {
    driverId: string;
    zoneId: string | null;
    startTime: Date;
    endTime: Date;
  }): Promise<T>;
}

/**
 * Shared validator and creator for direct scheduled driver shifts, used by
 * both driver self-scheduling and admin manual shift creation.
 */
export async function createScheduledDriverShift<T>(
  repository: ScheduledShiftRepositoryPort<T>,
  driverId: string,
  dto: { startTime: string; endTime: string; zoneId?: string | null },
): Promise<T> {
  const startTime = new Date(dto.startTime);
  const endTime = new Date(dto.endTime);

  if (
    Number.isNaN(startTime.getTime()) ||
    Number.isNaN(endTime.getTime()) ||
    endTime <= startTime
  ) {
    throw new BadRequestException(DriverErrors.END_TIME_BEFORE_START);
  }

  const overlap = await repository.findOverlappingShift(
    driverId,
    startTime,
    endTime,
  );
  if (overlap) {
    throw new ConflictException(DriverErrors.SHIFT_OVERLAPS);
  }

  return repository.createShift({
    driverId,
    zoneId: dto.zoneId ?? null,
    startTime,
    endTime,
  });
}
