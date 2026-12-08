import {
  Controller,
  Get,
  Patch,
  Delete,
  Param,
  Query,
  Body,
  HttpCode,
  HttpStatus,
  Post,
  ParseUUIDPipe,
} from '@nestjs/common';
import { NotificationsService } from './notifications.service';
import {
  QueryNotificationsDto,
  MarkNotificationsReadDto,
  NotificationItemDto,
  PaginatedNotificationsResponseDto,
  MarkNotificationsReadResponseDto,
  DeleteReadNotificationsResponseDto,
  DeleteAllNotificationsResponseDto,
  DeleteNotificationResponseDto,
} from './dto/notification.dto';
import {
  DispatchAnnouncementDto,
  DispatchAnnouncementResponseDto,
} from './dto/dispatch-announcement.dto';
import { RequirePermissions } from 'src/common/decorators/permissions.decorator';
import { Permission } from '@prisma/client';
import { CurrentUser } from 'src/common/decorators/current-user.decorator';
import { ApiTags, ApiOperation, ApiBearerAuth } from '@nestjs/swagger';
import { ApiStandardResponse } from '../../common/decorators/api-response.decorator';

@ApiTags('Notifications')
@ApiBearerAuth()
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly notificationsService: NotificationsService) {}

  @ApiStandardResponse(PaginatedNotificationsResponseDto)
  @Get()
  @ApiOperation({ summary: 'List my notifications' })
  list(
    @CurrentUser('sub') userId: string,
    @Query() dto: QueryNotificationsDto,
  ) {
    return this.notificationsService.list(userId, dto);
  }

  @ApiStandardResponse()
  @Get('unread-count')
  @ApiOperation({ summary: 'Get unread notifications count' })
  unreadCount(@CurrentUser('sub') userId: string) {
    return this.notificationsService.getUnreadCount(userId);
  }

  @ApiStandardResponse(NotificationItemDto)
  @Get(':id')
  @ApiOperation({ summary: 'Get a specific notification by ID' })
  getOne(
    @CurrentUser('sub') userId: string,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.notificationsService.getOne(userId, id);
  }

  @ApiStandardResponse(MarkNotificationsReadResponseDto)
  @Patch('read')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Mark multiple notifications as read' })
  markRead(
    @CurrentUser('sub') userId: string,
    @Body() dto: MarkNotificationsReadDto,
  ) {
    return this.notificationsService.markRead(userId, dto);
  }

  @ApiStandardResponse(NotificationItemDto)
  @Patch(':id/read')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Mark a specific notification as read' })
  markOneRead(
    @CurrentUser('sub') userId: string,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.notificationsService.markOneRead(userId, id);
  }

  @ApiStandardResponse(DeleteReadNotificationsResponseDto)
  @Delete('read')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete all read notifications' })
  deleteAllRead(@CurrentUser('sub') userId: string) {
    return this.notificationsService.deleteAllRead(userId);
  }

  @ApiStandardResponse(DeleteAllNotificationsResponseDto)
  @Delete()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Clear all notifications for current user' })
  deleteAll(@CurrentUser('sub') userId: string) {
    return this.notificationsService.deleteAll(userId);
  }

  @ApiStandardResponse(DeleteNotificationResponseDto)
  @Delete(':id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete a specific notification' })
  deleteOne(
    @CurrentUser('sub') userId: string,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.notificationsService.deleteOne(userId, id);
  }

  @ApiStandardResponse(DispatchAnnouncementResponseDto)
  @Post('admin/announcements')
  @RequirePermissions(Permission.MANAGE_ANNOUNCEMENTS)
  @ApiOperation({ summary: 'Dispatch an announcement to a target audience' })
  dispatchAnnouncement(@Body() dto: DispatchAnnouncementDto) {
    return this.notificationsService.dispatchAnnouncement(dto);
  }
}
