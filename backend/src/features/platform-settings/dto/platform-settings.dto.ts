import {
  IsString,
  IsOptional,
  IsBoolean,
  IsNumber,
  IsInt,
  IsPositive,
  Min,
  MaxLength,
  IsUrl,
  IsEmail,
  IsDateString,
  Max,
  Matches,
  IsIn,
  ValidateIf,
} from 'class-validator';
import { Transform, Type } from 'class-transformer';
import { ApiProperty } from '@nestjs/swagger';
import { DriverErrors } from '../../../common/constants/response.constants';

export class UpdatePlatformSettingsDto {
  // ─── Financial ─────────────────────────────────────────────────────────────
  @ApiProperty({ example: 'EGP', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(10)
  currency?: string;

  @ApiProperty({ example: 0.1, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  defaultCommissionRate?: number;

  @ApiProperty({ example: 20, required: false })
  @IsInt()
  @IsOptional()
  @Type(() => Number)
  deliveryCommissionRate?: number;

  @ApiProperty({ example: 10, required: false })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  driverManagerCommissionRate?: number;

  @ApiProperty({ example: 10, required: false })
  @IsInt()
  @IsOptional()
  @Type(() => Number)
  customOrderPlatformFee?: number;

  @ApiProperty({ example: 14, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  defaultTaxRate?: number;

  @ApiProperty({ example: 50, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minOrderAmount?: number;

  // ─── Delivery ──────────────────────────────────────────────────────────────
  @ApiProperty({ example: 10, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  baseDeliveryFee?: number;

  @ApiProperty({
    example: 20,
    required: false,
    description:
      'Percentage discount applied to combined multi-vendor delivery fees in the same delivery group (0-100). Default 20.',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  multiVendorDeliveryDiscountPercent?: number;

  @ApiProperty({ example: 2, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKm?: number;

  @ApiProperty({ example: 2, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmBicycle?: number;

  @ApiProperty({ example: 3, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmMotorcycle?: number;

  @ApiProperty({ example: 5, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmCar?: number;

  @ApiProperty({ example: 8, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmMinibus?: number;

  @ApiProperty({ example: 4, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmTukTuk?: number;

  @ApiProperty({ example: 4, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmMotorTricycle?: number;

  @ApiProperty({ example: 8, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmQuarterTruck?: number;

  @ApiProperty({ example: 12, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  pricePerKmHalfTruck?: number;

  @ApiProperty({
    example: 0,
    required: false,
    description: 'Max limit on delivery fee',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFee?: number;

  @ApiProperty({
    example: 15,
    required: false,
    description:
      'Absolute minimum customer delivery fee in EGP. Applied after the per-vehicle min/max matrix, so a vehicle override still wins. 0 disables the global floor.',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFee?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeBicycle?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeBicycle?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeMotorcycle?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeMotorcycle?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeCar?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeCar?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeMinibus?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeMinibus?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeTukTuk?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeTukTuk?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeMotorTricycle?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeMotorTricycle?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeQuarterTruck?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeQuarterTruck?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDeliveryFeeHalfTruck?: number;

  @ApiProperty({ example: 0, required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryFeeHalfTruck?: number;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowBicycle?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowMotorcycle?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowCar?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowMinibus?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowTukTuk?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowMotorTricycle?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowQuarterTruck?: boolean;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  allowHalfTruck?: boolean;

  @ApiProperty({
    example: 0,
    required: false,
    description: 'Distance below which fixed price is applied',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minOrderKm?: number;

  @ApiProperty({
    example: 0,
    required: false,
    description: 'Fixed price applied if distance is below minOrderKm',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  minDistanceFixedPrice?: number;

  @ApiProperty({ example: 15, required: false })
  @IsNumber()
  @Min(1)
  @Max(5000)
  @IsOptional()
  @Type(() => Number)
  maxDeliveryRadiusKm?: number;

  @ApiProperty({ example: 5, required: false })
  @IsNumber()
  @Min(0.5)
  @Max(500)
  @IsOptional()
  @Type(() => Number)
  driverSearchRadiusKm?: number;

  @ApiProperty({ example: 2, required: false })
  @IsNumber()
  @Min(0.5)
  @Max(250)
  @IsOptional()
  @Type(() => Number)
  driverSearchRadiusStepKm?: number;

  @ApiProperty({ example: 15, required: false })
  @IsNumber()
  @Min(1)
  @Max(1500)
  @IsOptional()
  @Type(() => Number)
  driverSearchRadiusMaxKm?: number;

  @ApiProperty({ example: 5, required: false })
  @IsInt()
  @Min(1)
  @Max(50)
  @IsOptional()
  @Type(() => Number)
  driverSearchMaxAttempts?: number;

  @ApiProperty({
    example: 200,
    required: false,
    description:
      'Max candidates to fetch from Redis geo-radius before SQL filtering (10-2000).',
  })
  @IsInt()
  @Min(10)
  @Max(2000)
  @IsOptional()
  @Type(() => Number)
  driverSearchGeoCandidateLimit?: number;

  @ApiProperty({
    example: 30,
    required: false,
    description:
      'Driver location freshness TTL in seconds (15-3600; must exceed stationary GPS heartbeat).',
  })
  @IsInt()
  @Min(15)
  @Max(3600)
  @IsOptional()
  @Type(() => Number)
  driverLocationFreshnessTtlSecs?: number;

  @ApiProperty({
    example: 100,
    required: false,
    description:
      'Location precision reduction in meters for customer-facing tracking (0-5000; 0 = exact).',
  })
  @IsInt()
  @Min(0)
  @Max(5000)
  @IsOptional()
  @Type(() => Number)
  driverLocationPrecisionMeters?: number;

  @ApiProperty({
    example: 5,
    required: false,
    description:
      'Smart grouping (km): max straight-line distance between any two vendor branches that may share one delivery group.',
  })
  @IsNumber()
  @Min(0.1)
  @Max(500)
  @IsOptional()
  @Type(() => Number)
  groupingMaxBranchDistanceKm?: number;

  @ApiProperty({
    example: 25,
    required: false,
    description:
      'Smart grouping (km): max straight-line distance from a vendor branch to the customer drop-off for that vendor to be groupable at all.',
  })
  @IsNumber()
  @Min(0.1)
  @Max(500)
  @IsOptional()
  @Type(() => Number)
  groupingMaxVendorCustomerDistanceKm?: number;

  @ApiProperty({
    example: 5,
    required: false,
    minimum: 1,
    maximum: 20,
    description:
      'Maximum unique stores or branches (pickup stops) allowed in a single order (1-20; setting to 1 restricts orders to a single store and single branch). Default 5.',
  })
  @IsInt()
  @Min(1)
  @Max(20)
  @IsOptional()
  @Type(() => Number)
  maxMultiVendorVendors?: number;

  // ─── Order behaviour ───────────────────────────────────────────────────────

  @ApiProperty({ example: 1500, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  autoCancelPendingMins?: number;

  @ApiProperty({
    example: 5,
    required: false,
    description:
      'Interval in minutes between repeated Super Admin alert notifications for pending/unassigned/awaiting-payment orders (orders are never auto-cancelled)',
  })
  @IsInt()
  @Min(1)
  @Max(1440)
  @IsOptional()
  @Type(() => Number)
  staleOrderAlertIntervalMins?: number;

  @ApiProperty({ example: 15, required: false })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  mobileWalletTimeoutMins?: number;

  @ApiProperty({ example: 60, required: false })
  @IsInt()
  @Min(5)
  @Max(600)
  @IsOptional()
  @Type(() => Number)
  driverAcceptTimeoutSecs?: number;

  @ApiProperty({ example: 300, required: false })
  @IsInt()
  @Min(10)
  @Max(3600)
  @IsOptional()
  @Type(() => Number)
  dispatchHandoffDedupeTtlSecs?: number;

  @ApiProperty({ example: 120, required: false })
  @IsInt()
  @Min(15)
  @Max(900)
  @IsOptional()
  @Type(() => Number)
  assistDecisionTimeoutSecs?: number;

  @ApiProperty({ example: 500, required: false })
  @IsInt()
  @IsOptional()
  @Type(() => Number)
  maxNegativeDriverBalance?: number;

  @ApiProperty({ example: 3, required: false })
  @IsInt()
  @Min(1)
  @Max(20)
  @IsOptional()
  @Type(() => Number)
  maxDispatchBatchSize?: number;

  @ApiProperty({
    example: 1,
    required: false,
    description:
      'Maximum active orders a driver can carry at the same time (1-10). Default 1.',
  })
  @IsInt()
  @Min(1)
  @Max(10)
  @IsOptional()
  @Type(() => Number)
  maxActiveOrdersPerDriver?: number;

  @ApiProperty({
    example: 50,
    required: false,
    description:
      'Percentage of the delivery fee given to the driver for stacked orders beyond order 1 (0-100). Remainder goes to platform.',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  stackedOrderDriverPercentage?: number;

  @ApiProperty({
    example: 40,
    required: false,
    description:
      'Platform cut percentage of the delivery fee for batched/stacked orders beyond order 1 (0-100).',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  batchedDeliveryCommissionRate?: number;

  @ApiProperty({
    example: 10,
    required: false,
    description:
      'Driver manager cut percentage of the delivery fee for batched/stacked orders (0-100).',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  batchedDriverManagerCommissionRate?: number;

  @ApiProperty({
    example: 20,
    required: false,
    description:
      'Platform delivery cut percentage for multi-vendor orders (0-100).',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  multiVendorDeliveryCommissionRate?: number;

  @ApiProperty({
    example: 10,
    required: false,
    description:
      'Driver manager cut percentage for multi-vendor orders (0-100).',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  multiVendorDriverManagerCommissionRate?: number;

  @ApiProperty({
    example: 70,
    required: false,
    description:
      'Driver delivery cut percentage for multi-vendor orders (0-100).',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  multiVendorDriverPercentage?: number;

  @ApiProperty({
    example: 2.0,
    required: false,
    description:
      'Maximum straight-line distance (km) between vendor branches eligible for batch order assignment (0-100).',
  })
  @IsNumber()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  batchMaxVendorDistanceKm?: number;

  @ApiProperty({
    example: 2.5,
    required: false,
    description:
      'Maximum straight-line distance (km) between customer drop-off points eligible for batch order assignment (0-100).',
  })
  @IsNumber()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  batchMaxCustomerDistanceKm?: number;

  // ─── Maintenance ───────────────────────────────────────────────────────────
  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  isMaintenanceMode?: boolean;

  // ─── Android app ──────────────────────────────────────────────────────────
  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  androidMinVersion?: string;

  @ApiProperty({ example: '1.1.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  androidLatestVersion?: string;

  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  androidForceUpdate?: boolean;

  @ApiProperty({
    example: 'https://play.google.com/store/apps/details?id=com.otlob.customer',
    required: false,
    nullable: true,
  })
  @Transform(({ value }) =>
    typeof value === 'string' && value.trim() === '' ? null : value,
  )
  @ValidateIf((_, v) => v !== null && v !== undefined && v !== '')
  @IsUrl()
  @IsOptional()
  androidStoreUrl?: string | null;

  // ─── iOS app ──────────────────────────────────────────────────────────────
  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  iosMinVersion?: string;

  @ApiProperty({ example: '1.1.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  iosLatestVersion?: string;

  @ApiProperty({
    example: 2,
    required: false,
    description: 'Max active orders a customer can have',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  maxActiveOrdersPerCustomer?: number;

  @ApiProperty({
    example: true,
    required: false,
    description: 'Requires prior delivery to place multiple orders',
  })
  @IsBoolean()
  @IsOptional()
  requirePriorDeliveryForMultipleOrders?: boolean;

  @ApiProperty({
    example: 5,
    required: false,
    description: 'Max OTP attempts before block',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  maxOtpAttempts?: number;

  @ApiProperty({
    example: 900,
    required: false,
    description: 'OTP expiry in seconds',
  })
  @IsInt()
  @Min(60)
  @IsOptional()
  @Type(() => Number)
  otpExpirySeconds?: number;

  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  iosForceUpdate?: boolean;

  @ApiProperty({
    example: 'https://apps.apple.com/app/otlobegy',
    required: false,
    nullable: true,
  })
  @Transform(({ value }) =>
    typeof value === 'string' && value.trim() === '' ? null : value,
  )
  @ValidateIf((_, v) => v !== null && v !== undefined && v !== '')
  @IsUrl()
  @IsOptional()
  iosStoreUrl?: string | null;

  // ─── Driver App versioning ────────────────────────────────────────────────
  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  driverAndroidMinVersion?: string;

  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  driverAndroidLatestVersion?: string;

  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  driverAndroidForceUpdate?: boolean;

  @ApiProperty({
    example: 'https://play.google.com/store/apps/details?id=com.otlob.driver',
    required: false,
    nullable: true,
  })
  @Transform(({ value }) =>
    typeof value === 'string' && value.trim() === '' ? null : value,
  )
  @ValidateIf((_, v) => v !== null && v !== undefined && v !== '')
  @IsUrl()
  @IsOptional()
  driverAndroidStoreUrl?: string | null;

  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  driverIosMinVersion?: string;

  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  driverIosLatestVersion?: string;

  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  driverIosForceUpdate?: boolean;

  @ApiProperty({
    example: 'https://apps.apple.com/app/otlob-driver',
    required: false,
    nullable: true,
  })
  @Transform(({ value }) =>
    typeof value === 'string' && value.trim() === '' ? null : value,
  )
  @ValidateIf((_, v) => v !== null && v !== undefined && v !== '')
  @IsUrl()
  @IsOptional()
  driverIosStoreUrl?: string | null;

  // ─── Vendor Admin App versioning ──────────────────────────────────────────
  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  vendorAndroidMinVersion?: string;

  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  vendorAndroidLatestVersion?: string;

  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  vendorAndroidForceUpdate?: boolean;

  @ApiProperty({
    example: 'https://play.google.com/store/apps/details?id=com.otlob.vendor',
    required: false,
    nullable: true,
  })
  @Transform(({ value }) =>
    typeof value === 'string' && value.trim() === '' ? null : value,
  )
  @ValidateIf((_, v) => v !== null && v !== undefined && v !== '')
  @IsUrl()
  @IsOptional()
  vendorAndroidStoreUrl?: string | null;

  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  vendorIosMinVersion?: string;

  @ApiProperty({ example: '1.0.0', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(20)
  vendorIosLatestVersion?: string;

  @ApiProperty({ example: false, required: false })
  @IsBoolean()
  @IsOptional()
  vendorIosForceUpdate?: boolean;

  @ApiProperty({
    example: 'https://apps.apple.com/app/otlob-vendor',
    required: false,
    nullable: true,
  })
  @Transform(({ value }) =>
    typeof value === 'string' && value.trim() === '' ? null : value,
  )
  @ValidateIf((_, v) => v !== null && v !== undefined && v !== '')
  @IsUrl()
  @IsOptional()
  vendorIosStoreUrl?: string | null;

  // ─── Support contact ──────────────────────────────────────────────────────
  @ApiProperty({ example: 'support@otlobegy.com', required: false })
  @IsEmail()
  @IsOptional()
  supportEmail?: string;

  @ApiProperty({ example: '+201234567890', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(30)
  supportPhone?: string;

  @ApiProperty({ example: '+201234567890', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(30)
  supportWhatsapp?: string;

  // ─── Legal ────────────────────────────────────────────────────────────────
  @ApiProperty({ example: 'https://otlobegy.com/terms', required: false })
  @IsUrl()
  @IsOptional()
  termsUrl?: string;

  @ApiProperty({ example: 'https://otlobegy.com/privacy', required: false })
  @IsUrl()
  @IsOptional()
  privacyUrl?: string;

  // ─── Retention / Cleanup (days) ─────────────────────────────────────────────
  @ApiProperty({
    example: 90,
    required: false,
    description: 'Days before all old orders are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionOrdersDays?: number;

  @ApiProperty({
    example: 60,
    required: false,
    description: 'Days before archived conversations are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionArchivedChatsDays?: number;

  @ApiProperty({
    example: 30,
    required: false,
    description: 'Days before old notifications are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionNotificationsDays?: number;

  @ApiProperty({
    example: 7,
    required: false,
    description: 'Days after expiry before sessions are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionExpiredSessionsDays?: number;

  @ApiProperty({
    example: 180,
    required: false,
    description: 'Days before audit logs are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionAuditLogsDays?: number;

  @ApiProperty({
    example: 7,
    required: false,
    description: 'Days before abandoned carts are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionAbandonedCartsDays?: number;

  @ApiProperty({
    example: 90,
    required: false,
    description:
      'Days after an order settles before its mobile-wallet payment receipt screenshot is deleted from disk and cleared from the order (order row itself is kept)',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionPaymentReceiptsDays?: number;

  @ApiProperty({
    example: 30,
    required: false,
    description:
      'Days after a shift ends before its driver start-photo (selfie) is deleted from disk and cleared from the shift (shift row itself is kept)',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionShiftStartPhotosDays?: number;

  @ApiProperty({
    example: 90,
    required: false,
    description:
      'Days after an order settles before its pickup proof photo is deleted from disk and cleared from the order (order row itself is kept)',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionPickupPhotosDays?: number;

  @ApiProperty({
    example: 90,
    required: false,
    description:
      'Days after an order settles before its delivery proof photo is deleted from disk and cleared from the order (order row itself is kept)',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionDeliveryPhotosDays?: number;

  @ApiProperty({
    example: 365,
    required: false,
    description: 'Days before wallet transactions are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionWalletTransactionsDays?: number;

  @ApiProperty({
    example: 365,
    required: false,
    description: 'Days before statistics records are hard-deleted',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  retentionStatisticsDays?: number;

  @ApiProperty({
    example: 5,
    required: false,
    description: 'Max distance for bicycle dispatch',
  })
  @IsNumber()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  maxKmForBicycle?: number;

  // ─── Coins ──────────────────────────────────────────────────────────────────
  @ApiProperty({
    example: 1,
    required: false,
    description: 'Value of 1 coin (e.g. 1 = 1 EGP)',
  })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  coinValue?: number;

  @ApiProperty({
    example: 10,
    required: false,
    description: 'Amount spent to earn 1 coin (e.g. 10 = 10 EGP)',
  })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  amountSpentPerCoin?: number;

  @ApiProperty({
    example: 100,
    required: false,
    description: 'Minimum coins required to use for partial payment',
  })
  @IsInt()
  @IsPositive()
  @IsOptional()
  @Type(() => Number)
  minCoinsToUse?: number;

  // ─── Driver Bonus System ──────────────────────────────────────────────────
  @ApiProperty({
    example: false,
    required: false,
    description: 'Master switch for driver bonus',
  })
  @IsBoolean()
  @IsOptional()
  driverBonusActive?: boolean;

  @ApiProperty({
    example: 5,
    required: false,
    description: 'Bonus amount (e.g. 5 = 5 EGP)',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  driverBonusAmount?: number;

  @ApiProperty({
    example: '2026-12-01T00:00:00Z',
    required: false,
    description: 'Start date of the bonus period',
  })
  @IsDateString()
  @IsOptional()
  driverBonusStartDate?: Date;

  @ApiProperty({
    example: '2026-12-31T23:59:59Z',
    required: false,
    description: 'End date of the bonus period',
  })
  @IsDateString()
  @IsOptional()
  driverBonusEndDate?: Date;

  @ApiProperty({
    example: false,
    required: false,
    description:
      'If true, customer pays the bonus as a fee. If false, platform pays.',
  })
  @IsBoolean()
  @IsOptional()
  driverBonusPaidByCustomer?: boolean;

  // ─── High Value Orders ────────────────────────────────────────────────────
  @ApiProperty({
    example: 2000,
    required: false,
    description:
      'Threshold for high value orders (e.g. 2000 = 2000 EGP). 0 to disable.',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  highValueOrderThreshold?: number;

  @ApiProperty({
    example: 20,
    required: false,
    description:
      'Upfront percentage rate for high value cash orders (e.g. 20 = 20%)',
  })
  @IsInt()
  @Min(0)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  highValueUpfrontRate?: number;

  // ─── Driver Shifts & Tier Rewards ─────────────────────────────────────────
  @ApiProperty({
    example: false,
    required: false,
    description: 'Master switch for driver shifts feature',
  })
  @IsBoolean()
  @IsOptional()
  driverShiftsEnabled?: boolean;

  @ApiProperty({
    example: true,
    required: false,
    description:
      'Master switch for the driver break system. When off, drivers cannot request breaks and pending requests cannot be approved (admin grant still works as an override). Active breaks can always be ended.',
  })
  @IsBoolean()
  @IsOptional()
  breaksEnabled?: boolean;

  @ApiProperty({
    example: 5,
    required: false,
    description:
      'Fixed Gold surcharge (in EGP) added once to total delivery cost per eligible order across Standard, Ride, and Custom Delivery; allocated to Gold drivers or retained by platform for Silver (default)/Bronze drivers.',
  })
  @IsNumber({ allowNaN: false, allowInfinity: false })
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  goldTierBonusPerOrder?: number;

  @ApiProperty({
    example: 5,
    required: false,
    description:
      'Fixed amount (in EGP) deducted from a Bronze driver’s eligible order earnings.',
  })
  @IsNumber({ allowNaN: false, allowInfinity: false })
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  bronzeTierDeductionAmount?: number;

  @ApiProperty({
    example: 3,
    required: false,
    description:
      'Fixed amount (in EGP) deducted from the primary supervisor’s eligible earnings attributable to a Bronze driver.',
  })
  @IsNumber({ allowNaN: false, allowInfinity: false })
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  bronzeSupervisorDeductionAmount?: number;

  @ApiProperty({
    example: true,
    required: false,
    description:
      'Enable/disable the weekly Friday automatic driver ranking evaluation',
  })
  @IsBoolean()
  @IsOptional()
  driverRankingAutoEvalEnabled?: boolean;

  @ApiProperty({
    example: '00:05',
    required: false,
    description:
      'Friday evaluation wall-clock time (HH:mm in configured project timezone)',
  })
  @IsString()
  @IsOptional()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, {
    message: DriverErrors.INVALID_EVAL_TIME,
  })
  driverRankingEvalTime?: string;

  @ApiProperty({
    example: 95,
    required: false,
    description:
      'Minimum performance percentage (1-100) for GOLD driver tier. Must be strictly greater than silver threshold. Default 95.',
  })
  @IsInt()
  @Min(1)
  @Max(100)
  @IsOptional()
  @Type(() => Number)
  driverRankingGoldThreshold?: number;

  @ApiProperty({
    example: 85,
    required: false,
    description:
      'Minimum performance percentage (0-99) for SILVER driver tier. Must be strictly less than gold threshold. Default 85.',
  })
  @IsInt()
  @Min(0)
  @Max(99)
  @IsOptional()
  @Type(() => Number)
  driverRankingSilverThreshold?: number;

  @ApiProperty({
    example: 5,
    required: false,
    description:
      'Grace period in minutes after a shift scheduled start time during which starting counts as on-time. Starting after this grace window is still allowed until shift endTime but counts as late in weekly ranking. Default 5.',
  })
  @IsInt()
  @Min(0)
  @Max(120)
  @IsOptional()
  @Type(() => Number)
  driverShiftGraceMinutes?: number;

  @ApiProperty({
    example: 30,
    required: false,
    description:
      'How many minutes before a scheduled shift start time a driver is allowed to start their shift early. Default 30.',
  })
  @IsInt()
  @Min(0)
  @Max(180)
  @IsOptional()
  @Type(() => Number)
  driverShiftEarlyStartMinutes?: number;

  // ─── Driver Settlement ────────────────────────────────────────────────────
  @ApiProperty({
    example: 10,
    required: false,
    description:
      'Number of delivered orders after which a driver with a negative wallet balance must settle (transfer what they owe to the platform wallet) before receiving new orders. 0 disables.',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  driverSettlementOrderThreshold?: number;

  // ─── Driver Breaks ────────────────────────────────────────────────────
  @ApiProperty({
    example: 60,
    required: false,
    description: 'Max total break minutes allowed per shift',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxBreakMinutesPerShift?: number;

  @ApiProperty({
    example: 2,
    required: false,
    description: 'Max number of breaks allowed per shift',
  })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  maxBreaksPerShift?: number;

  @ApiProperty({
    example: 30,
    required: false,
    description:
      'Max minutes for a single break before it is auto-ended by the system',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  maxSingleBreakMinutes?: number;

  @ApiProperty({
    example: 15,
    required: false,
    description:
      'Minutes a break request stays PENDING before the system auto-rejects it',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  pendingBreakExpiryMins?: number;
}

// Used by mobile clients to check app version requirements
export class AppVersionCheckDto {
  @ApiProperty({ enum: ['android', 'ios'] })
  @IsString()
  @IsIn(['android', 'ios'])
  platform!: 'android' | 'ios';

  @ApiProperty({ example: '1.0.0' })
  @IsString()
  version!: string;

  @ApiProperty({
    enum: ['customer', 'driver', 'vendor'],
    required: false,
    default: 'customer',
    description:
      'Which Otlob mobile application is checking its version (customer, driver, or vendor). Defaults to customer for older clients.',
  })
  @IsOptional()
  @IsString()
  @IsIn(['customer', 'driver', 'vendor'])
  appType?: 'customer' | 'driver' | 'vendor';
}

// ─── Public Projection ──────────────────────────────────────────────────────
export class PublicPlatformSettingsDto {
  @ApiProperty({ example: false })
  isMaintenanceMode: boolean;

  @ApiProperty({ example: 'EGP' })
  currency: string;

  @ApiProperty({ example: 50 })
  minOrderAmount: number;

  @ApiProperty({ example: 14 })
  defaultTaxRate: number;

  @ApiProperty({ example: 15 })
  baseDeliveryFee: number;

  @ApiProperty({ example: 0 })
  customOrderPlatformFee: number;

  @ApiProperty({ example: 3 })
  pricePerKm: number;

  @ApiProperty({ example: 2 })
  pricePerKmBicycle: number;

  @ApiProperty({ example: 3 })
  pricePerKmMotorcycle: number;

  @ApiProperty({ example: 5 })
  pricePerKmCar: number;

  @ApiProperty({ example: 8 })
  pricePerKmMinibus: number;

  @ApiProperty({ example: 4 })
  pricePerKmTukTuk: number;

  @ApiProperty({ example: 4 })
  pricePerKmMotorTricycle: number;

  @ApiProperty({ example: 8 })
  pricePerKmQuarterTruck: number;

  @ApiProperty({ example: 12 })
  pricePerKmHalfTruck: number;

  @ApiProperty({ example: true })
  allowBicycle: boolean;

  @ApiProperty({ example: true })
  allowMotorcycle: boolean;

  @ApiProperty({ example: true })
  allowCar: boolean;

  @ApiProperty({ example: true })
  allowMinibus: boolean;

  @ApiProperty({ example: true })
  allowTukTuk: boolean;

  @ApiProperty({ example: true })
  allowMotorTricycle: boolean;

  @ApiProperty({ example: true })
  allowQuarterTruck: boolean;

  @ApiProperty({ example: true })
  allowHalfTruck: boolean;

  @ApiProperty({ example: 1 })
  coinValue: number;

  @ApiProperty({ example: 10 })
  amountSpentPerCoin: number;

  @ApiProperty({ example: 1 })
  minCoinsToUse: number;

  @ApiProperty({ required: false })
  homeCoverUrl?: string;

  @ApiProperty({ required: false })
  motorcycleIconUrl?: string;

  @ApiProperty({ required: false })
  carIconUrl?: string;

  @ApiProperty({ required: false })
  minibusIconUrl?: string;

  @ApiProperty({ required: false })
  tukTukIconUrl?: string;

  @ApiProperty({ required: false })
  bicycleIconUrl?: string;

  @ApiProperty({ required: false })
  motorTricycleIconUrl?: string;

  @ApiProperty({ required: false })
  quarterTruckIconUrl?: string;

  @ApiProperty({ required: false })
  halfTruckIconUrl?: string;

  @ApiProperty({ required: false })
  deliveryBannerIconUrl?: string;

  @ApiProperty({
    example: {
      minVersion: '1.0.0',
      latestVersion: '1.0.0',
      forceUpdate: false,
      storeUrl:
        'https://play.google.com/store/apps/details?id=com.otlob.customer',
    },
  })
  android: any;

  @ApiProperty({
    example: {
      minVersion: '1.0.0',
      latestVersion: '1.0.0',
      forceUpdate: false,
      storeUrl: 'https://apps.apple.com/app/id1234567890',
    },
  })
  ios: any;

  @ApiProperty({
    example: {
      email: 'support@otlob.com',
      phone: '+201000000000',
      whatsapp: '+201000000000',
    },
  })
  support: any;

  @ApiProperty({
    example: {
      termsUrl: 'https://otlob-egy.online/terms',
      privacyUrl: 'https://otlob-egy.online/privacy',
    },
  })
  legal: any;
}
