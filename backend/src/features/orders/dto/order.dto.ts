import {
  IsBoolean,
  IsUUID,
  IsNotEmpty,
  IsEnum,
  IsIn,
  IsOptional,
  IsString,
  IsArray,
  ArrayMinSize,
  ArrayMaxSize,
  IsNumber,
  IsInt,
  IsISO8601,
  Min,
  Max,
  MaxLength,
  ValidateIf,
} from 'class-validator';
import { Type } from 'class-transformer';
import {
  DeliveryIncidentResponsibility,
  OrderStatus,
  PaymentMethod,
  OrderType,
  VehicleType,
} from '@prisma/client';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class PlaceOrderDto {
  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  @IsUUID()
  @IsNotEmpty()
  vendorId!: string;

  @ApiProperty({ enum: PaymentMethod })
  @IsEnum(PaymentMethod)
  @IsNotEmpty()
  paymentMethod!: PaymentMethod;

  @ApiProperty({ example: '123 Street, Cairo' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(500)
  deliveryAddress!: string;

  @ApiProperty({
    example: [31.2357, 30.0444],
    description: '[longitude, latitude]',
    type: [Number],
  })
  @IsArray()
  @ArrayMinSize(2)
  @ArrayMaxSize(2)
  @IsNumber({}, { each: true })
  deliveryLocation!: [number, number];

  @ApiProperty({ example: 'Extra napkins please', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(300)
  specialRequest?: string;

  @ApiProperty({
    example: 50,
    required: false,
    description: 'Number of coins to use for partial or full payment',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  coinsToUse?: number;
}

export class OrderFeeEstimateDto {
  @ApiProperty({ description: 'Vendor branch to delivery distance in km' })
  distanceKm!: number;

  @ApiProperty()
  deliveryFee!: number;

  @ApiProperty()
  serviceFee!: number;

  @ApiProperty()
  driverBonusFee!: number;

  @ApiProperty()
  tax!: number;

  @ApiProperty()
  coinsUsed!: number;

  @ApiProperty()
  discount!: number;

  @ApiProperty()
  coinsEarned!: number;

  @ApiProperty()
  grandTotal!: number;

  @ApiProperty()
  upfrontAmount!: number;

  @ApiPropertyOptional()
  subtotal?: number;

  @ApiPropertyOptional()
  isSplit?: boolean;

  @ApiPropertyOptional()
  vendorCount?: number;

  @ApiPropertyOptional()
  branchCount?: number;

  @ApiPropertyOptional()
  deliveryCount?: number;

  @ApiPropertyOptional({
    description:
      'Whether the customer pays driverBonusFee inside grandTotal (false when platform-funded)',
  })
  driverBonusPaidByCustomer?: boolean;
}

export class PlaceCustomOrderDto {
  @ApiProperty({ enum: [OrderType.CUSTOM_DELIVERY, OrderType.RIDE] })
  @IsIn([OrderType.CUSTOM_DELIVERY, OrderType.RIDE])
  @IsNotEmpty()
  type!: OrderType;

  @ApiProperty({ enum: PaymentMethod })
  @IsEnum(PaymentMethod)
  @IsNotEmpty()
  paymentMethod!: PaymentMethod;

  @ApiProperty({ example: '123 Street, Cairo' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(500)
  pickupAddress!: string;

  @ApiProperty({
    example: [31.2357, 30.0444],
    description: '[longitude, latitude]',
    type: [Number],
  })
  @IsArray()
  @ArrayMinSize(2)
  @ArrayMaxSize(2)
  @IsNumber({}, { each: true })
  pickupLocation!: [number, number];

  @ApiProperty({ example: '456 Avenue, Giza' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(500)
  deliveryAddress!: string;

  @ApiProperty({
    example: [31.2, 30.0111],
    description: '[longitude, latitude]',
    type: [Number],
  })
  @IsArray()
  @ArrayMinSize(2)
  @ArrayMaxSize(2)
  @IsNumber({}, { each: true })
  deliveryLocation!: [number, number];

  @ApiProperty({ enum: VehicleType })
  @IsEnum(VehicleType)
  @IsNotEmpty()
  vehicleType!: VehicleType;

  @ApiProperty({ example: 'A small box with documents', required: false })
  @ValidateIf((o: PlaceCustomOrderDto) => o.type === OrderType.CUSTOM_DELIVERY)
  @IsString()
  @IsNotEmpty()
  @MaxLength(1000)
  itemDetails?: string;

  @ApiProperty({ example: 'Fragile!', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(300)
  specialRequest?: string;

  @ApiProperty({
    example: 50,
    required: false,
    description: 'Number of coins to use for partial or full payment',
  })
  @IsInt()
  @Min(1)
  @IsOptional()
  @Type(() => Number)
  coinsToUse?: number;
}

export class PlaceDirectOrderDto {
  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  @IsUUID()
  @IsNotEmpty()
  customerId!: string;

  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  @IsUUID()
  @IsNotEmpty()
  vendorId!: string;

  @ApiProperty({ required: false })
  @IsUUID()
  @IsOptional()
  productId?: string;

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  productName?: string;

  @ApiProperty({ example: 150 })
  @IsInt()
  @Min(0)
  @Type(() => Number)
  price!: number;

  @ApiProperty({ example: 1, default: 1 })
  @IsInt()
  @Min(1)
  @Max(99)
  @IsOptional()
  @Type(() => Number)
  quantity?: number = 1;

  @ApiProperty({ enum: PaymentMethod, default: PaymentMethod.CASH_ON_DELIVERY })
  @IsEnum(PaymentMethod)
  @IsOptional()
  paymentMethod?: PaymentMethod = PaymentMethod.CASH_ON_DELIVERY;

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  @MaxLength(500)
  deliveryAddress?: string;

  @ApiProperty({
    example: [31.2357, 30.0444],
    description: '[longitude, latitude]',
    type: [Number],
    required: false,
  })
  @IsArray()
  @ArrayMinSize(2)
  @ArrayMaxSize(2)
  @IsNumber({}, { each: true })
  @IsOptional()
  deliveryLocation?: [number, number];

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  @MaxLength(300)
  specialRequest?: string;
}

export class UpdateOrderStatusDto {
  @ApiProperty({ enum: OrderStatus })
  @IsEnum(OrderStatus)
  @IsNotEmpty()
  status!: OrderStatus;

  @ApiProperty({ example: 'Out of stock', required: false })
  @IsString()
  @IsOptional()
  @MaxLength(300)
  note?: string;

  @ApiProperty({
    example: 20,
    description: 'Estimated prep time in minutes (for ACCEPTED)',
    required: false,
  })
  @IsInt()
  @Min(1)
  @Max(120)
  @IsOptional()
  @Type(() => Number)
  estimatedPrepTime?: number;

  @ApiProperty({
    description:
      'Optional vendor fulfillment ID when updating a specific portion of a multi-vendor or multi-branch order',
    required: false,
  })
  @IsUUID()
  @IsOptional()
  fulfillmentId?: string;

  @ApiPropertyOptional({
    description:
      'Optional delivery group ID when updating a specific delivery trip of an order',
  })
  @IsUUID()
  @IsOptional()
  deliveryGroupId?: string;

  @ApiProperty({
    description: 'Pickup proof photo URL (required when status is PICKED_UP)',
    required: false,
  })
  @IsString()
  @IsOptional()
  @MaxLength(600)
  pickupImageUrl?: string;

  @ApiProperty({
    description: 'Delivery proof photo URL (required when status is DELIVERED)',
    required: false,
  })
  @IsString()
  @IsOptional()
  @MaxLength(600)
  deliveryImageUrl?: string;
}

export class RespondToDispatchDto {
  @ApiProperty({ enum: ['ACCEPTED', 'REJECTED'] })
  @IsEnum(['ACCEPTED', 'REJECTED'])
  @IsNotEmpty()
  response!: 'ACCEPTED' | 'REJECTED';
}

export class QueryOrdersDto {
  @ApiProperty({ enum: OrderStatus, required: false })
  @IsEnum(OrderStatus)
  @IsOptional()
  status?: OrderStatus;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
  })
  @IsUUID()
  @IsOptional()
  vendorId?: string;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
  })
  @IsUUID()
  @IsOptional()
  driverId?: string;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
  })
  @IsUUID()
  @IsOptional()
  customerId?: string;

  @ApiPropertyOptional({
    example: '2026-12-16T00:00:00.000Z',
    description: 'Inclusive ISO-8601 start date/time filter on order createdAt',
  })
  @IsISO8601()
  @IsOptional()
  from?: string;

  @ApiPropertyOptional({
    example: '2026-12-16T23:59:59.999Z',
    description: 'Inclusive ISO-8601 end date/time filter on order createdAt',
  })
  @IsISO8601()
  @IsOptional()
  to?: string;

  @ApiProperty({ example: 1, required: false, default: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number = 1;

  @ApiProperty({ example: 20, required: false, default: 20, maximum: 50 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit?: number = 20;
}

export class AdminAssignDriverDto {
  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  @IsUUID()
  @IsNotEmpty()
  driverId!: string;

  @ApiPropertyOptional({
    description:
      'Optional delivery group ID when assigning a driver to a specific delivery trip',
  })
  @IsUUID()
  @IsOptional()
  deliveryGroupId?: string;

  @ApiPropertyOptional({
    enum: DeliveryIncidentResponsibility,
    enumName: 'DeliveryIncidentResponsibility',
    description:
      'Responsibility classification when replacing an already-assigned driver (for weekly ranking)',
  })
  @IsEnum(DeliveryIncidentResponsibility)
  @IsOptional()
  previousDriverResponsibility?: DeliveryIncidentResponsibility;

  @ApiPropertyOptional({
    example: 'Driver asked to drop order mid-pickup without excuse',
    maxLength: 500,
    description: 'Reason for driver reassignment',
  })
  @IsString()
  @IsOptional()
  @MaxLength(500)
  reassignmentReason?: string;
}

export class ConfirmPaymentDto {
  @ApiProperty({ example: true })
  @IsBoolean()
  @IsNotEmpty()
  received!: boolean;
}

export class CancelOrderDto {
  @ApiPropertyOptional({
    example: 'Changed my mind',
    description: 'Optional reason for cancelling the order',
  })
  @IsString()
  @IsOptional()
  @MaxLength(300)
  reason?: string;

  @ApiPropertyOptional({
    enum: DeliveryIncidentResponsibility,
    enumName: 'DeliveryIncidentResponsibility',
    description:
      'Optional admin/support responsibility classification when an order already had an assigned driver',
  })
  @IsEnum(DeliveryIncidentResponsibility)
  @IsOptional()
  responsibility?: DeliveryIncidentResponsibility;

  @ApiPropertyOptional({
    description:
      'Specific driverId attributed when responsibility is DRIVER_AT_FAULT on multi-group orders',
  })
  @IsUUID()
  @IsOptional()
  responsibleDriverId?: string;
}

export class QueryQuickReorderDto {
  @ApiPropertyOptional({
    example: 12,
    default: 12,
    minimum: 1,
    maximum: 20,
    description: 'Maximum number of quick-reorder items to return',
  })
  @IsInt()
  @Min(1)
  @Max(20)
  @IsOptional()
  @Type(() => Number)
  limit?: number;
}

export class QuickReorderOptionDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  name!: string;

  @ApiPropertyOptional({ nullable: true })
  nameAr?: string | null;

  @ApiProperty()
  priceAdded!: number;
}

export class QuickReorderItemDto {
  @ApiProperty({
    description:
      'Stable deduplication key for (vendorId, productId, variantId, selectedUnit, optionIds)',
  })
  key!: string;

  @ApiProperty()
  productId!: string;

  @ApiProperty()
  productName!: string;

  @ApiPropertyOptional({ nullable: true })
  productNameAr?: string | null;

  @ApiPropertyOptional({ nullable: true })
  variantId?: string | null;

  @ApiPropertyOptional({ nullable: true })
  variantName?: string | null;

  @ApiPropertyOptional({ nullable: true })
  variantNameAr?: string | null;

  @ApiProperty({ example: 'package', enum: ['package', 'strip'] })
  selectedUnit!: string;

  @ApiProperty({ type: [String] })
  optionIds!: string[];

  @ApiProperty({ type: [QuickReorderOptionDto] })
  options!: QuickReorderOptionDto[];

  @ApiPropertyOptional({ nullable: true })
  imageUrl?: string | null;

  @ApiProperty({
    description:
      'Current live unit price (EGP), including active offers, strip pricing, and selected option add-ons',
  })
  unitPrice!: number;

  @ApiPropertyOptional({
    nullable: true,
    description:
      'Original unit price before active offer / comparePrice discount, if discounted',
  })
  originalPrice?: number | null;

  @ApiProperty()
  vendorId!: string;

  @ApiProperty()
  vendorName!: string;

  @ApiPropertyOptional({ nullable: true })
  vendorNameAr?: string | null;

  @ApiPropertyOptional({ nullable: true })
  vendorLogo?: string | null;

  @ApiProperty({ example: 'OPEN' })
  vendorStatus!: string;

  @ApiProperty()
  isVendorOpen!: boolean;

  @ApiProperty({
    description: 'Number of past delivered orders containing this exact item',
  })
  orderCount!: number;

  @ApiProperty({
    description: 'ISO timestamp of the most recent delivered order for this item',
  })
  lastOrderedAt!: string;
}

export class QuickReorderResponseDto {
  @ApiProperty({ type: [QuickReorderItemDto] })
  items!: QuickReorderItemDto[];
}

