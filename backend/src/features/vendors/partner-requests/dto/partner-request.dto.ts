import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsBoolean,
  IsEmail,
  IsEnum,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

import {
  PartnerBusinessRole,
  PartnerRequestStatus,
} from '@prisma/client';

export { PartnerBusinessRole, PartnerRequestStatus };

export class CreatePartnerRequestDto {
  @ApiProperty({ example: 'Nile Grill Restaurant', maxLength: 150 })
  @IsString()
  @IsNotEmpty()
  @MaxLength(150)
  businessName!: string;

  @ApiProperty({ example: 'Ahmed', maxLength: 80 })
  @IsString()
  @IsNotEmpty()
  @MaxLength(80)
  firstName!: string;

  @ApiProperty({ example: 'El-Alfy', maxLength: 80 })
  @IsString()
  @IsNotEmpty()
  @MaxLength(80)
  lastName!: string;

  @ApiProperty({
    example: 'Restaurants',
    maxLength: 100,
    description: 'Business vertical / category name',
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(100)
  businessType!: string;

  @ApiPropertyOptional({
    example: '550e8400-e29b-41d4-a716-446655440000',
    description: 'Optional VendorVertical ID when chosen from active verticals',
  })
  @IsOptional()
  @IsUUID()
  verticalId?: string;

  @ApiProperty({ example: 1, minimum: 1, maximum: 100, default: 1 })
  @IsInt()
  @Min(1)
  @Max(100)
  @Type(() => Number)
  branchesCount!: number;

  @ApiProperty({
    enum: PartnerBusinessRole,
    enumName: 'PartnerBusinessRole',
    example: PartnerBusinessRole.OWNER,
  })
  @IsEnum(PartnerBusinessRole)
  roleInBusiness!: PartnerBusinessRole;

  @ApiProperty({
    example: true,
    description: 'Whether the business currently holds a trade license',
  })
  @IsBoolean()
  hasTradeLicense!: boolean;

  @ApiProperty({ example: 'partner@store.com', maxLength: 150 })
  @IsEmail()
  @MaxLength(150)
  email!: string;

  @ApiProperty({ example: '+201097345351', maxLength: 30 })
  @IsString()
  @IsNotEmpty()
  @MaxLength(30)
  mobileNumber!: string;

  @ApiPropertyOptional({ example: '+20502345678', maxLength: 30 })
  @IsOptional()
  @IsString()
  @MaxLength(30)
  storeLandline?: string;

  @ApiPropertyOptional({ example: true, default: false })
  @IsOptional()
  @IsBoolean()
  whatsappUpdates?: boolean;

  @ApiPropertyOptional({
    example: 'Located in El Mansoura, El Gomhouria St.',
    maxLength: 500,
  })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  notes?: string;
}

export class UpdatePartnerRequestStatusDto {
  @ApiProperty({
    enum: PartnerRequestStatus,
    enumName: 'PartnerRequestStatus',
    example: PartnerRequestStatus.CONTACTED,
  })
  @IsEnum(PartnerRequestStatus)
  status!: PartnerRequestStatus;

  @ApiPropertyOptional({
    example: 'Called the owner and scheduled onboarding.',
    maxLength: 500,
  })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  adminNotes?: string;
}

export class QueryPartnerRequestsDto {
  @ApiPropertyOptional({
    enum: PartnerRequestStatus,
    enumName: 'PartnerRequestStatus',
  })
  @IsOptional()
  @IsEnum(PartnerRequestStatus)
  status?: PartnerRequestStatus;

  @ApiPropertyOptional({ example: 1, default: 1 })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Type(() => Number)
  page?: number = 1;

  @ApiPropertyOptional({ example: 20, default: 20 })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(100)
  @Type(() => Number)
  limit?: number = 20;
}

export class PartnerRequestApplicantDto {
  @ApiProperty({ type: String })
  id!: string;

  @ApiProperty({ type: String })
  name!: string;

  @ApiPropertyOptional({ type: String, nullable: true })
  avatar?: string | null;

  @ApiProperty({ type: String })
  phone!: string;

  @ApiProperty({ type: String })
  email!: string;
}

export class PartnerRequestReviewerDto {
  @ApiProperty({ type: String })
  id!: string;

  @ApiPropertyOptional({ type: String, nullable: true })
  name?: string | null;
}

export class PartnerRequestItemDto {
  @ApiProperty({ type: String })
  id!: string;

  @ApiProperty({ type: String })
  userId!: string;

  @ApiProperty({ type: String })
  businessName!: string;

  @ApiProperty({ type: String })
  firstName!: string;

  @ApiProperty({ type: String })
  lastName!: string;

  @ApiProperty({ type: String })
  businessType!: string;

  @ApiPropertyOptional({ type: String, nullable: true })
  verticalId?: string | null;

  @ApiProperty({ type: Number })
  branchesCount!: number;

  @ApiProperty({
    enum: PartnerBusinessRole,
    enumName: 'PartnerBusinessRole',
  })
  roleInBusiness!: PartnerBusinessRole;

  @ApiProperty({ type: Boolean })
  hasTradeLicense!: boolean;

  @ApiProperty({ type: String })
  email!: string;

  @ApiProperty({ type: String })
  mobileNumber!: string;

  @ApiPropertyOptional({ type: String, nullable: true })
  storeLandline?: string | null;

  @ApiProperty({ type: Boolean })
  whatsappUpdates!: boolean;

  @ApiPropertyOptional({ type: String, nullable: true })
  notes?: string | null;

  @ApiProperty({
    enum: PartnerRequestStatus,
    enumName: 'PartnerRequestStatus',
  })
  status!: PartnerRequestStatus;

  @ApiPropertyOptional({ type: String, nullable: true })
  adminNotes?: string | null;

  @ApiPropertyOptional({ type: String, nullable: true })
  reviewedById?: string | null;

  @ApiPropertyOptional({ type: Date, nullable: true })
  reviewedAt?: Date | null;

  @ApiProperty({ type: Date })
  createdAt!: Date;

  @ApiProperty({ type: Date })
  updatedAt!: Date;

  @ApiPropertyOptional({ type: () => PartnerRequestApplicantDto, nullable: true })
  applicant?: PartnerRequestApplicantDto | null;

  @ApiPropertyOptional({ type: () => PartnerRequestReviewerDto, nullable: true })
  reviewer?: PartnerRequestReviewerDto | null;
}

export class PaginatedPartnerRequestsResponseDto {
  @ApiProperty({ type: () => PartnerRequestItemDto, isArray: true })
  items!: PartnerRequestItemDto[];

  @ApiProperty({ type: Number })
  total!: number;

  @ApiProperty({ type: Number })
  pendingCount!: number;

  @ApiProperty({ type: Number })
  page!: number;

  @ApiProperty({ type: Number })
  limit!: number;

  @ApiProperty({ type: Number })
  totalPages!: number;
}
