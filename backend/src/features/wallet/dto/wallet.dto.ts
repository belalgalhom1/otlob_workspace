import {
  IsString,
  IsEnum,
  IsBoolean,
  IsOptional,
  IsInt,
  IsNumber,
  Min,
  Max,
  IsUrl,
  MaxLength,
  IsDateString,
} from 'class-validator';
import { Type } from 'class-transformer';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { WalletType } from '@prisma/client';

export class CreateMobileWalletDto {
  @ApiProperty({ example: '01012345678' })
  @IsString()
  number!: string;

  @ApiProperty({ enum: WalletType })
  @IsEnum(WalletType)
  type!: WalletType;

  @ApiProperty({ example: true, required: false })
  @IsBoolean()
  @IsOptional()
  isActive?: boolean;
}

export class CreateWalletTopUpDto {
  @ApiProperty({ example: 'wallet-uuid' })
  @IsString()
  platformWalletId!: string;

  @ApiProperty({ example: 500.5 })
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  @Type(() => Number)
  amount!: number;

  @ApiProperty({ example: 'https://storage.com/receipt.jpg' })
  @IsUrl()
  receiptUrl!: string;
}

export class ReviewWalletTopUpDto {
  @ApiProperty({ example: 'APPROVED', enum: ['APPROVED', 'REJECTED'] })
  @IsEnum(['APPROVED', 'REJECTED'])
  status!: 'APPROVED' | 'REJECTED';

  @ApiPropertyOptional({
    example: 'Transfer receipt verified / Receipt amount mismatch',
    description: 'Optional review notes or rejection reason visible to driver',
  })
  @IsString()
  @IsOptional()
  @MaxLength(500)
  notes?: string;
}

export class ProcessManualTransactionDto {
  @ApiProperty({ example: 31.5, description: 'Positive or negative amount (supports piasters/decimals up to 2 places)' })
  @IsNumber({ maxDecimalPlaces: 2 })
  @Type(() => Number)
  amount!: number;

  @ApiProperty({ example: 'PAYOUT', description: 'Type of transaction' })
  @IsString()
  type!: string;

  @ApiProperty({ example: 'Bank wire transfer #123456', required: false })
  @IsString()
  @IsOptional()
  description?: string;

  @ApiProperty({
    example: 'Bonus for weekend surge deliveries',
    required: false,
    description: 'Driver-facing note for manual wallet adjustments',
  })
  @IsString()
  @IsOptional()
  note?: string;

  @ApiProperty({ example: 'order-123', required: false })
  @IsString()
  @IsOptional()
  referenceId?: string;

  @ApiProperty({ example: 'admin-tx-uuid', required: false })
  @IsString()
  @IsOptional()
  idempotencyKey?: string;
}

export enum SettlementLogCategory {
  ALL = 'ALL',
  TOPUP_REQUEST = 'TOPUP_REQUEST',
  DRIVER_SETTLEMENT = 'DRIVER_SETTLEMENT',
  VENDOR_SETTLEMENT = 'VENDOR_SETTLEMENT',
  DRIVER_MANAGER_SETTLEMENT = 'DRIVER_MANAGER_SETTLEMENT',
}

export enum SettlementLogStatusFilter {
  ALL = 'ALL',
  APPROVED = 'APPROVED',
  REJECTED = 'REJECTED',
  PENDING = 'PENDING',
  COMPLETED = 'COMPLETED',
}

export class QuerySettlementLogsDto {
  @ApiPropertyOptional({
    enum: SettlementLogCategory,
    default: SettlementLogCategory.ALL,
  })
  @IsEnum(SettlementLogCategory)
  @IsOptional()
  category?: SettlementLogCategory;

  @ApiPropertyOptional({
    enum: SettlementLogStatusFilter,
    default: SettlementLogStatusFilter.ALL,
  })
  @IsEnum(SettlementLogStatusFilter)
  @IsOptional()
  status?: SettlementLogStatusFilter;

  @ApiPropertyOptional({
    example: 'Ahmed',
    description: 'Search by driver, store, manager, reviewer name, phone, or notes',
  })
  @IsString()
  @IsOptional()
  @MaxLength(120)
  search?: string;

  @ApiPropertyOptional({ example: '2026-12-01T00:00:00.000Z' })
  @IsDateString()
  @IsOptional()
  from?: string;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59.999Z' })
  @IsDateString()
  @IsOptional()
  to?: string;

  @ApiPropertyOptional({ default: 1, minimum: 1 })
  @IsInt()
  @Min(1)
  @Type(() => Number)
  @IsOptional()
  page?: number;

  @ApiPropertyOptional({ default: 30, minimum: 1, maximum: 100 })
  @IsInt()
  @Min(1)
  @Max(100)
  @Type(() => Number)
  @IsOptional()
  limit?: number;
}

export enum PlatformTransactionSource {
  ALL = 'ALL',
  DRIVER = 'DRIVER',
  VENDOR = 'VENDOR',
  DRIVER_MANAGER = 'DRIVER_MANAGER',
}

export class QueryPlatformTransactionsDto {
  @ApiPropertyOptional({
    enum: PlatformTransactionSource,
    default: PlatformTransactionSource.ALL,
  })
  @IsEnum(PlatformTransactionSource)
  @IsOptional()
  source?: PlatformTransactionSource;

  @ApiPropertyOptional({
    example: 'DELIVERY_FEE',
    description: 'Filter by transaction type (e.g. DELIVERY_FEE, CASH_COLLECTED, ORDER_REVENUE, COMMISSION_DEDUCTION, PENALTY, PAYOUT)',
  })
  @IsString()
  @IsOptional()
  @MaxLength(60)
  type?: string;

  @ApiPropertyOptional({
    example: 'ORD-1001',
    description: 'Search by driver, store, manager name, phone, order number, reference, or description',
  })
  @IsString()
  @IsOptional()
  @MaxLength(120)
  search?: string;

  @ApiPropertyOptional({ example: '2026-12-01T00:00:00.000Z' })
  @IsDateString()
  @IsOptional()
  from?: string;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59.999Z' })
  @IsDateString()
  @IsOptional()
  to?: string;

  @ApiPropertyOptional({ default: 1, minimum: 1 })
  @IsInt()
  @Min(1)
  @Type(() => Number)
  @IsOptional()
  page?: number;

  @ApiPropertyOptional({ default: 30, minimum: 1, maximum: 100 })
  @IsInt()
  @Min(1)
  @Max(100)
  @Type(() => Number)
  @IsOptional()
  limit?: number;
}
