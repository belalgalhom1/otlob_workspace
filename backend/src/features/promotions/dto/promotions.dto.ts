import {
  IsArray,
  IsString,
  IsNotEmpty,
  IsOptional,
  IsBoolean,
  IsInt,
  IsEnum,
  IsUUID,
  IsUrl,
  Min,
  IsDate,
  ValidateIf,
} from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';
import { PromotionType } from '@prisma/client';
import { Type, Transform } from 'class-transformer';

export class CreatePromotionDto {
  @ApiProperty({ example: 'Summer Sale', required: false })
  @IsString()
  @IsOptional()
  title?: string;

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  imageUrl?: string;

  @ApiProperty({ type: 'string', format: 'binary', required: false })
  @IsOptional()
  file?: Express.Multer.File;

  @ApiProperty({ example: 'عروض الصيف', required: false })
  @IsString()
  @IsOptional()
  titleAr?: string;

  @ApiProperty({ example: 'Get 50% off on all items', required: false })
  @IsString()
  @IsOptional()
  description?: string;

  @ApiProperty({
    example: 'احصل على خصم 50% على جميع المنتجات',
    required: false,
  })
  @IsString()
  @IsOptional()
  descriptionAr?: string;

  @ApiProperty({ enum: PromotionType, default: PromotionType.BANNER })
  @IsEnum(PromotionType)
  @IsOptional()
  type?: PromotionType;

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
  productId?: string;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
    description:
      'Optional business type (VendorVertical) ID. When set, the banner appears at the top of that business type screen; when omitted/null, it appears on the Home screen.',
  })
  @Transform(({ value }) => (value === '' ? null : value))
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsUUID()
  @IsOptional()
  verticalId?: string | null;

  @ApiProperty({ example: 'https://example.com', required: false })
  @IsUrl()
  @IsOptional()
  externalUrl?: string;

  @ApiProperty({ default: true })
  @IsBoolean()
  @IsOptional()
  @Transform(({ value }) => {
    if (value === 'true' || value === true) return true;
    if (value === 'false' || value === false) return false;
    return value;
  })
  isActive?: boolean;

  @ApiProperty({ default: 0 })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  sortOrder?: number;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  startDate?: Date;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  endDate?: Date;
}

export class CreateOfferDto {
  @ApiProperty()
  @IsUUID()
  @IsNotEmpty()
  productId!: string;

  @ApiProperty({
    required: false,
    description:
      'Optional variant ID. If omitted, applies to product directly or all variants.',
  })
  @IsUUID()
  @IsOptional()
  variantId?: string;

  @ApiProperty()
  @IsUUID()
  @IsNotEmpty()
  vendorId!: string;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
    nullable: true,
    description:
      'Legacy single business type (VendorVertical) ID. Prefer showOnHome + verticalIds for multi-place offers.',
  })
  @Transform(({ value }) => (value === '' ? null : value))
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsUUID()
  @IsOptional()
  verticalId?: string | null;

  @ApiProperty({
    required: false,
    default: true,
    description:
      'Whether this offer appears on the Customer Home Screen (Hot Deals). Can be combined with verticalIds.',
  })
  @IsBoolean()
  @IsOptional()
  showOnHome?: boolean;

  @ApiProperty({
    required: false,
    type: [String],
    example: ['550e8400-e29b-41d4-a716-446655440000'],
    description:
      'List of business type (VendorVertical) IDs where this offer should appear (e.g., Restaurants, Pharmacies). Can be combined with showOnHome.',
  })
  @IsArray()
  @IsUUID(undefined, { each: true })
  @IsOptional()
  verticalIds?: string[];

  @ApiProperty()
  @IsInt()
  @Min(0)
  originalPrice!: number;

  @ApiProperty()
  @IsInt()
  @Min(0)
  offerPrice!: number;

  @ApiProperty({ required: false })
  @IsInt()
  @IsOptional()
  sortOrder?: number;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  startDate?: Date;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  endDate?: Date;
}

export class UpdateOfferDto {
  @ApiProperty({ required: false, description: 'Optional variant ID' })
  @IsUUID()
  @IsOptional()
  variantId?: string;

  @ApiProperty({
    required: false,
    nullable: true,
    description:
      'Legacy single business type (VendorVertical) ID. Prefer showOnHome + verticalIds for multi-place offers.',
  })
  @Transform(({ value }) => (value === '' ? null : value))
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsUUID()
  @IsOptional()
  verticalId?: string | null;

  @ApiProperty({
    required: false,
    description:
      'Whether this offer appears on the Customer Home Screen (Hot Deals). Can be combined with verticalIds.',
  })
  @IsBoolean()
  @IsOptional()
  showOnHome?: boolean;

  @ApiProperty({
    required: false,
    type: [String],
    description:
      'Full list of business type (VendorVertical) IDs where this offer should appear. Replaces existing vertical placements.',
  })
  @IsArray()
  @IsUUID(undefined, { each: true })
  @IsOptional()
  verticalIds?: string[];

  @ApiProperty({ required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  originalPrice?: number;

  @ApiProperty({ required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  offerPrice?: number;

  @ApiProperty({ required: false })
  @IsBoolean()
  @IsOptional()
  isActive?: boolean;

  @ApiProperty({ required: false })
  @IsInt()
  @IsOptional()
  sortOrder?: number;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  startDate?: Date;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  endDate?: Date;
}

export class UpdatePromotionDto {
  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  title?: string;

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  titleAr?: string;

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  description?: string;

  @ApiProperty({ required: false })
  @IsString()
  @IsOptional()
  descriptionAr?: string;

  @ApiProperty({ enum: PromotionType, required: false })
  @IsEnum(PromotionType)
  @IsOptional()
  type?: PromotionType;

  @ApiProperty({ required: false })
  @IsUUID()
  @IsOptional()
  vendorId?: string;

  @ApiProperty({ required: false })
  @IsUUID()
  @IsOptional()
  productId?: string;

  @ApiProperty({
    required: false,
    nullable: true,
    description:
      'Optional business type (VendorVertical) ID. Pass null to move banner back to Home screen.',
  })
  @Transform(({ value }) => (value === '' ? null : value))
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsUUID()
  @IsOptional()
  verticalId?: string | null;

  @ApiProperty({ required: false })
  @IsUrl()
  @IsOptional()
  externalUrl?: string;

  @ApiProperty({ required: false })
  @IsBoolean()
  @IsOptional()
  isActive?: boolean;

  @ApiProperty({ required: false })
  @IsInt()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  sortOrder?: number;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  startDate?: Date;

  @ApiProperty({ required: false })
  @IsDate()
  @IsOptional()
  @Type(() => Date)
  endDate?: Date;
}
