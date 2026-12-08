import {
  IsOptional,
  IsBoolean,
  IsEnum,
  IsInt,
  Min,
  Max,
  IsArray,
  IsUUID,
  ArrayMaxSize,
} from 'class-validator';
import { Type, Transform } from 'class-transformer';
import { NotificationType } from '@prisma/client';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class QueryNotificationsDto {
  @ApiProperty({ example: true, required: false })
  @IsOptional()
  @IsBoolean()
  @Transform(({ value }) =>
    value === true || value === 'true'
      ? true
      : value === false || value === 'false'
        ? false
        : value,
  )
  unreadOnly?: boolean;

  @ApiProperty({ enum: NotificationType, required: false })
  @IsOptional()
  @IsEnum(NotificationType)
  type?: NotificationType;

  @ApiProperty({ example: 1, required: false, default: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(500)
  page?: number = 1;

  @ApiProperty({ example: 20, required: false, default: 20, maximum: 50 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit?: number = 20;
}

export class MarkNotificationsReadDto {
  @ApiProperty({ type: [String], required: false })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(100)
  @IsUUID(undefined, { each: true })
  ids?: string[];
}

export class CreateNotificationDto {
  @ApiProperty({ example: 'user-id-123' })
  userId!: string;

  @ApiProperty({ example: 'New Order' })
  title!: string;

  @ApiProperty({ example: 'طلب جديد', required: false })
  titleAr?: string | null;

  @ApiProperty({ example: 'Your order has been accepted', required: false })
  body?: string | null;

  @ApiProperty({ example: 'تم قبول طلبك', required: false })
  bodyAr?: string | null;

  @ApiProperty({ enum: NotificationType })
  type!: NotificationType;

  @ApiProperty({ required: false })
  data?: Record<string, any>;

  @ApiPropertyOptional({
    description: 'Set false for ephemeral alerts (e.g., dispatches)',
  })
  persist?: boolean;

  @ApiPropertyOptional({ description: 'Optional push time-to-live in seconds' })
  ttlSeconds?: number;

  @ApiPropertyOptional({
    description: 'Optional FCM collapseKey / Android notification tag',
  })
  collapseKey?: string;

  @ApiPropertyOptional({
    description: 'Optional Android notification tag override',
  })
  tag?: string;
}

export class NotificationItemDto {
  @ApiProperty({ type: String })
  id!: string;

  @ApiProperty({ type: String })
  userId!: string;

  @ApiProperty({ type: String })
  title!: string;

  @ApiPropertyOptional({ type: String, nullable: true })
  titleAr?: string | null;

  @ApiPropertyOptional({ type: String, nullable: true })
  body?: string | null;

  @ApiPropertyOptional({ type: String, nullable: true })
  bodyAr?: string | null;

  @ApiProperty({ enum: NotificationType, enumName: 'NotificationType' })
  type!: NotificationType;

  @ApiProperty({ type: Boolean })
  isRead!: boolean;

  @ApiPropertyOptional({ type: Object, nullable: true })
  data?: object | null;

  @ApiProperty({ type: Date })
  createdAt!: Date;
}

export class PaginatedNotificationsResponseDto {
  @ApiProperty({ type: () => NotificationItemDto, isArray: true })
  notifications!: NotificationItemDto[];

  @ApiProperty({ type: Number })
  total!: number;

  @ApiProperty({ type: Number })
  page!: number;

  @ApiProperty({ type: Number })
  limit!: number;

  @ApiProperty({ type: Number })
  totalPages!: number;

  @ApiProperty({ type: Number })
  unreadCount!: number;
}

export class MarkNotificationsReadResponseDto {
  @ApiProperty({ type: Number })
  marked!: number;
}

export class DeleteReadNotificationsResponseDto {
  @ApiProperty({ type: Number })
  deleted!: number;
}

export class DeleteAllNotificationsResponseDto {
  @ApiProperty({ type: Number })
  deleted!: number;
}

export class DeleteNotificationResponseDto {
  @ApiProperty({ type: Boolean })
  deleted!: boolean;
}
