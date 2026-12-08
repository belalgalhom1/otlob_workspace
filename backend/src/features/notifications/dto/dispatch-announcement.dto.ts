import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsString,
  IsEnum,
  IsOptional,
  IsObject,
  MaxLength,
  IsIn,
  registerDecorator,
  ValidationOptions,
} from 'class-validator';
import { NotificationType } from '@prisma/client';

export enum AnnouncementAudience {
  CUSTOMERS = 'CUSTOMERS',
  DRIVERS = 'DRIVERS',
  VENDORS = 'VENDORS',
  ADMINS = 'ADMINS',
  ALL = 'ALL',
}

function IsStringRecord(validationOptions?: ValidationOptions) {
  return function (object: object, propertyName: string) {
    registerDecorator({
      name: 'isStringRecord',
      target: object.constructor,
      propertyName,
      options: validationOptions,
      validator: {
        validate(value: unknown) {
          if (value == null) return true;
          if (typeof value !== 'object' || Array.isArray(value)) return false;
          return Object.entries(value as Record<string, unknown>).every(
            ([k, v]) => typeof k === 'string' && typeof v === 'string',
          );
        },
      },
    });
  };
}

export class DispatchAnnouncementDto {
  @ApiProperty({
    enum: AnnouncementAudience,
    description: 'Target audience for the broadcast',
  })
  @IsEnum(AnnouncementAudience)
  audience!: AnnouncementAudience;

  @ApiProperty({ example: 'Flash Sale!' })
  @IsString()
  @MaxLength(200)
  title!: string;

  @ApiPropertyOptional({ example: 'تخفيضات كبرى!' })
  @IsString()
  @IsOptional()
  @MaxLength(200)
  titleAr?: string;

  @ApiProperty({ example: 'Get 50% off all orders today.' })
  @IsString()
  @MaxLength(1000)
  body!: string;

  @ApiPropertyOptional({
    example: 'احصل على خصم 50٪ على جميع الطلبات اليوم.',
  })
  @IsString()
  @IsOptional()
  @MaxLength(1000)
  bodyAr?: string;

  @ApiPropertyOptional({
    example: { campaignId: '123' },
    description: 'Optional deep link or analytics payload (string map)',
    type: 'object',
    additionalProperties: { type: 'string' },
  })
  @IsObject()
  @IsStringRecord({ message: 'data must be a string-to-string map' })
  @IsOptional()
  data?: Record<string, string>;

  @ApiPropertyOptional({
    enum: [NotificationType.ANNOUNCEMENT, NotificationType.SYSTEM],
    description: 'The type of notification to send. Defaults to ANNOUNCEMENT.',
    default: NotificationType.ANNOUNCEMENT,
  })
  @IsIn([NotificationType.ANNOUNCEMENT, NotificationType.SYSTEM])
  @IsOptional()
  type?: NotificationType;
}

export class DispatchAnnouncementResponseDto {
  @ApiProperty({ type: Boolean, example: true })
  success!: boolean;

  @ApiProperty({ type: Boolean, example: true })
  queued!: boolean;

  @ApiProperty({ enum: AnnouncementAudience })
  audience!: AnnouncementAudience;
}
