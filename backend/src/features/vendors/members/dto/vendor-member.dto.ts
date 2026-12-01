import {
  IsNotEmpty,
  IsEnum,
  IsUUID,
  IsOptional,
  IsString,
  IsEmail,
  MaxLength,
  ValidateIf,
} from 'class-validator';
import { VendorMemberRole } from '@prisma/client';
import { ApiProperty } from '@nestjs/swagger';

export class AddVendorMemberDto {
  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
  })
  @IsUUID()
  @IsOptional()
  userId?: string;

  @ApiProperty({
    example: 'member@example.com',
    required: false,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined && value !== '')
  @IsEmail()
  @IsOptional()
  email?: string;

  @ApiProperty({
    example: '+201012345678',
    required: false,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined && value !== '')
  @IsString()
  @MaxLength(32)
  @IsOptional()
  phone?: string;

  @ApiProperty({ enum: VendorMemberRole })
  @IsEnum(VendorMemberRole)
  @IsNotEmpty()
  role!: VendorMemberRole;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
    nullable: true,
    type: String,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsUUID()
  @IsOptional()
  branchId?: string | null;

  @ApiProperty({
    example: 'Branch Supervisor',
    required: false,
    nullable: true,
    type: String,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsString()
  @MaxLength(100)
  @IsOptional()
  title?: string | null;

  @ApiProperty({
    example: 'مشرف فرع',
    required: false,
    nullable: true,
    type: String,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsString()
  @MaxLength(100)
  @IsOptional()
  titleAr?: string | null;
}

export class UpdateVendorMemberRoleDto {
  @ApiProperty({ enum: VendorMemberRole })
  @IsEnum(VendorMemberRole)
  @IsNotEmpty()
  role!: VendorMemberRole;

  @ApiProperty({
    example: '550e8400-e29b-41d4-a716-446655440000',
    required: false,
    nullable: true,
    type: String,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsUUID()
  @IsOptional()
  branchId?: string | null;

  @ApiProperty({
    example: 'Branch Supervisor',
    required: false,
    nullable: true,
    type: String,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsString()
  @MaxLength(100)
  @IsOptional()
  title?: string | null;

  @ApiProperty({
    example: 'مشرف فرع',
    required: false,
    nullable: true,
    type: String,
  })
  @ValidateIf((_, value) => value !== null && value !== undefined)
  @IsString()
  @MaxLength(100)
  @IsOptional()
  titleAr?: string | null;
}
