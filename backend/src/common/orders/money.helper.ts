import { OrderType, VehicleType } from '@prisma/client';

const CENTS_SCALE = 100;

/**
 * Converts a finite monetary amount into exact integer piasters/cents so
 * intermediate arithmetic avoids IEEE-754 floating-point drift.
 */
export function toMoneyCents(value: number | string | null | undefined): number {
  const num = Number(value ?? 0);
  if (!Number.isFinite(num)) return 0;
  return Math.round((num + Math.sign(num) * Number.EPSILON) * CENTS_SCALE);
}

/**
 * Converts integer piasters/cents back to whole EGP integer using half-away-from-zero rounding.
 */
export function centsToWholeEgp(cents: number): number {
  if (!Number.isFinite(cents) || cents === 0) return 0;
  return Math.sign(cents) * Math.round(Math.abs(cents) / CENTS_SCALE);
}

/**
 * Converts integer piasters/cents to whole EGP integer ALWAYS rounding UP
 * away from zero whenever there is any fractional piaster (e.g. 1.10 -> 2,
 * 42.01 -> 43, 45.00 -> 45). Used for customer-facing charges so customers
 * always pay clean whole EGP without piaster change confusion.
 */
export function centsToCeilWholeEgp(cents: number): number {
  if (!Number.isFinite(cents) || cents === 0) return 0;
  return Math.sign(cents) * Math.ceil(Math.abs(cents) / CENTS_SCALE);
}

/**
 * Converts integer piasters/cents to exact 2-decimal number without IEEE-754 noise.
 */
export function centsToDecimalEgp(cents: number): number {
  if (!Number.isFinite(cents) || cents === 0) return 0;
  return Math.round(cents) / CENTS_SCALE;
}

/**
 * Rounds a monetary value cleanly to whole EGP using exact piaster scaling first.
 */
export function roundMoneyWholeEgp(
  value: number | string | null | undefined,
): number {
  return centsToWholeEgp(toMoneyCents(value));
}

/**
 * Rounds a customer-facing monetary value UP to whole EGP whenever any piaster
 * fraction exists (e.g. 1.10 -> 2, 1.00 -> 1).
 */
export function ceilMoneyWholeEgp(
  value: number | string | null | undefined,
): number {
  return centsToCeilWholeEgp(toMoneyCents(value));
}

/**
 * Rounds an internal monetary value to exact 2-decimal EGP (piasters/half-pounds,
 * e.g. 31.50, 4.50, 12.25) without IEEE-754 drift.
 */
export function roundMoneyDecimalEgp(
  value: number | string | null | undefined,
): number {
  return centsToDecimalEgp(toMoneyCents(value));
}

/**
 * Computes `Math.round(amount * ratio)` using scaled integer arithmetic so
 * percentage splits never drift due to floating-point representation.
 */
export function multiplyMoneyRatioToWholeEgp(
  amount: number | string | null | undefined,
  ratio: number,
): number {
  const amountCents = toMoneyCents(amount);
  const ratioBasisPoints = Number.isFinite(ratio)
    ? Math.round(ratio * 10_000)
    : 0;
  if (amountCents === 0 || ratioBasisPoints === 0) return 0;
  const scaled = (amountCents * ratioBasisPoints) / 10_000;
  return Math.sign(scaled) * Math.round(Math.abs(scaled) / CENTS_SCALE);
}

/**
 * Computes `amount * ratio` rounded to exact 2-decimal EGP (piasters, e.g.
 * `45 * 0.70 = 31.5`, `45 * 0.10 = 4.5`, `125 * 0.10 = 12.5`) using scaled
 * integer arithmetic to avoid IEEE-754 floating-point drift.
 */
export function multiplyMoneyRatioToDecimalEgp(
  amount: number | string | null | undefined,
  ratio: number,
): number {
  const amountCents = toMoneyCents(amount);
  const ratioBasisPoints = Number.isFinite(ratio)
    ? Math.round(ratio * 10_000)
    : 0;
  if (amountCents === 0 || ratioBasisPoints === 0) return 0;
  const resultCents = Math.round((amountCents * ratioBasisPoints) / 10_000);
  return centsToDecimalEgp(resultCents);
}

/**
 * Vehicle types that still require an active shift to receive Custom Delivery
 * and Ride orders when `driverShiftsEnabled` is enabled.
 */
export const SHIFT_REQUIRED_VEHICLE_TYPES: readonly VehicleType[] = [
  VehicleType.MOTORCYCLE,
  VehicleType.BICYCLE,
];

/**
 * Returns true if the given driver vehicle type is bound to active shift rules
 * (`MOTORCYCLE` and `BICYCLE`). All other vehicle types (`CAR`, `MINIBUS`,
 * `TUK_TUK`, `MOTOR_TRICYCLE`, `QUARTER_TRUCK`, `HALF_TRUCK`, etc.) can receive
 * Custom Delivery and Ride orders without an active shift.
 */
export function isShiftRequiredForVehicle(
  vehicleType?: string | VehicleType | null,
): boolean {
  return (
    vehicleType === VehicleType.MOTORCYCLE ||
    vehicleType === VehicleType.BICYCLE
  );
}

/**
 * Canonical shift eligibility rule shared across dispatch, search, and assist matching:
 * - When `driverShiftsEnabled` is false, NO driver requires an active shift.
 * - Standard Orders require an active shift whenever `driverShiftsEnabled` is true.
 * - Custom Delivery and Ride orders ONLY require an active shift for `MOTORCYCLE`
 *   and `BICYCLE` drivers; all other vehicle types may receive them with no shift.
 */
export function requiresActiveShiftForOrderType(
  driverShiftsEnabled: boolean | null | undefined,
  orderType?: string | OrderType | null,
  vehicleType?: string | VehicleType | null,
): boolean {
  if (!driverShiftsEnabled) return false;
  if (
    orderType === OrderType.CUSTOM_DELIVERY ||
    orderType === OrderType.RIDE
  ) {
    if (vehicleType != null && String(vehicleType).trim() !== '') {
      return isShiftRequiredForVehicle(vehicleType);
    }
    // Mixed vehicle pool (no single requested vehicle type): shift check applies
    // selectively to MOTORCYCLE & BICYCLE via `resolveShiftRequiredVehicleTypes`.
    return true;
  }
  return true;
}

/**
 * Resolves the subset of vehicle types that require an active shift in SQL
 * geo-search queries. Returns `undefined` when either no shift is required or
 * all eligible vehicle types require a shift (Standard orders).
 */
export function resolveShiftRequiredVehicleTypes(
  driverShiftsEnabled: boolean | null | undefined,
  orderType?: string | OrderType | null,
  requestedVehicleType?: string | VehicleType | null,
): readonly VehicleType[] | undefined {
  if (
    !requiresActiveShiftForOrderType(
      driverShiftsEnabled,
      orderType,
      requestedVehicleType,
    )
  ) {
    return undefined;
  }
  if (
    orderType === OrderType.CUSTOM_DELIVERY ||
    orderType === OrderType.RIDE
  ) {
    return SHIFT_REQUIRED_VEHICLE_TYPES;
  }
  return undefined;
}
