import {
  IsArray,
  IsBoolean,
  IsEnum,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { ApiProperty } from '@nestjs/swagger';

/**
 * Machine-readable rejection reasons. Kept as a stable enum so analytics and
 * the customer UI can localise them without parsing free text.
 */
export enum VendorRejectionCode {
  OUT_OF_STOCK = 'OUT_OF_STOCK',
  OUT_OF_DELIVERY_RANGE = 'OUT_OF_DELIVERY_RANGE',
  TOO_BUSY = 'TOO_BUSY',
  ITEM_UNAVAILABLE = 'ITEM_UNAVAILABLE',
  ADDRESS_UNREACHABLE = 'ADDRESS_UNREACHABLE',
  ORDER_TOO_LARGE = 'ORDER_TOO_LARGE',
  OTHER = 'OTHER',
}

export class RejectVendorFulfillmentDto {
  @ApiProperty({
    enum: VendorRejectionCode,
    example: VendorRejectionCode.OUT_OF_STOCK,
    description: 'Stable reason code for the rejection',
  })
  @IsEnum(VendorRejectionCode)
  code: VendorRejectionCode;

  @ApiProperty({
    example: 'We ran out of the main ingredient for this dish.',
    maxLength: 500,
    description: 'Human-readable reason shown to the customer',
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(500)
  reason: string;

  @ApiProperty({
    example: 'نفدت الكمية الأساسية من هذا الطبق.',
    required: false,
    maxLength: 500,
    description: 'Arabic reason, shown to Arabic-speaking customers',
  })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  reasonAr?: string;
}

export class UpdateOrderItemQuantityDto {
  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    description: 'Existing OrderItem ID belonging to this vendor fulfillment',
  })
  @IsUUID()
  orderItemId: string;

  @ApiProperty({
    example: 2,
    minimum: 1,
    maximum: 99,
    description: 'Updated quantity for this item',
  })
  @IsInt()
  @Min(1)
  @Max(99)
  @Type(() => Number)
  quantity: number;
}

export class AddVendorOrderItemDto {
  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
    description: 'Catalog product ID belonging to this vendor',
  })
  @IsOptional()
  @IsUUID()
  productId?: string;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440001',
    required: false,
    description: 'Variant ID when the catalog product has variants',
  })
  @IsOptional()
  @IsUUID()
  variantId?: string;

  @ApiProperty({
    type: [String],
    required: false,
    description: 'Selected option IDs for this catalog product',
  })
  @IsOptional()
  @IsArray()
  @IsUUID(undefined, { each: true })
  optionIds?: string[];

  @ApiProperty({
    example: 1,
    minimum: 1,
    maximum: 99,
    default: 1,
    description: 'Quantity of the added/replacement item',
  })
  @IsInt()
  @Min(1)
  @Max(99)
  @Type(() => Number)
  quantity: number;

  @ApiProperty({
    example: 'package',
    enum: ['package', 'strip'],
    required: false,
    default: 'package',
  })
  @IsOptional()
  @IsIn(['package', 'strip'])
  selectedUnit?: 'package' | 'strip';

  @ApiProperty({
    example: 'Fresh Orange Juice',
    required: false,
    maxLength: 200,
    description: 'Custom item name when adding an unlisted item',
  })
  @IsOptional()
  @IsString()
  @MaxLength(200)
  customName?: string;

  @ApiProperty({
    example: 45,
    required: false,
    minimum: 0,
    maximum: 10000000,
    description:
      'Custom integer unit price in EGP (required for unlisted items; optional override for catalog items)',
  })
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(10_000_000)
  @Type(() => Number)
  customPrice?: number;

  @ApiProperty({
    example: 'Replaced unavailable item',
    required: false,
    maxLength: 300,
  })
  @IsOptional()
  @IsString()
  @MaxLength(300)
  specialRequest?: string;
}

export class ReplaceVendorOrderItemDto {
  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    description: 'Existing OrderItem ID to mark unavailable and replace',
  })
  @IsUUID()
  orderItemId: string;

  @ApiProperty({
    type: AddVendorOrderItemDto,
    description: 'Replacement item details',
  })
  @ValidateNested()
  @Type(() => AddVendorOrderItemDto)
  replacement: AddVendorOrderItemDto;
}

export class EditVendorOrderItemsDto {
  @ApiProperty({
    type: [UpdateOrderItemQuantityDto],
    required: false,
    description: 'Existing items whose quantities should be updated',
  })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => UpdateOrderItemQuantityDto)
  updateItems?: UpdateOrderItemQuantityDto[];

  @ApiProperty({
    type: [String],
    required: false,
    description: 'Existing OrderItem IDs to mark unavailable/remove',
  })
  @IsOptional()
  @IsArray()
  @IsUUID(undefined, { each: true })
  removeItemIds?: string[];

  @ApiProperty({
    type: [ReplaceVendorOrderItemDto],
    required: false,
    description: 'Existing items to replace with substitute items',
  })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ReplaceVendorOrderItemDto)
  replaceItems?: ReplaceVendorOrderItemDto[];

  @ApiProperty({
    type: [AddVendorOrderItemDto],
    required: false,
    description: 'New items to add to this vendor portion',
  })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => AddVendorOrderItemDto)
  addItems?: AddVendorOrderItemDto[];

  @ApiProperty({
    example: 'Pepsi was out of stock so we replaced it with 7Up.',
    required: false,
    maxLength: 500,
    description: 'Optional message/note explaining the modification to the customer',
  })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;

  @ApiProperty({
    example: true,
    required: false,
    default: true,
    description: 'Whether to post an automatic change summary in the order chat',
  })
  @IsOptional()
  @IsBoolean()
  notifyInChat?: boolean;
}
