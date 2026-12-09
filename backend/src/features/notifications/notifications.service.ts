import {
  Injectable,
  Logger,
  BadRequestException,
  NotFoundException,
  ForbiddenException,
  Optional,
} from '@nestjs/common';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PushService } from '../../infrastructure/push/push.service';
import { PushSendOptions } from '../../infrastructure/push/push.interface';
import { SocketService } from '../../infrastructure/socket/socket.service';
import {
  QueryNotificationsDto,
  MarkNotificationsReadDto,
  CreateNotificationDto,
} from './dto/notification.dto';
import {
  DispatchAnnouncementDto,
  AnnouncementAudience,
} from './dto/dispatch-announcement.dto';
import {
  DevicePlatform,
  Language,
  NotificationType,
  Prisma,
  Role,
} from '@prisma/client';
import {
  CommonErrors,
  NotificationErrors,
} from 'src/common/constants/response.constants';
import { createHash, randomUUID } from 'crypto';
import { WS_EVENTS } from '../../common/events/ws-events';
import {
  EVENT_JOBS,
  QUEUES,
} from '../../infrastructure/queue/queues.constants';

export const SOCKET_EVENTS = {
  NOTIFICATION: WS_EVENTS.NOTIFICATION,
  NOTIFICATION_READ: WS_EVENTS.NOTIFICATION_READ,
  CHAT_MESSAGE: WS_EVENTS.CHAT_MESSAGE,
  CHAT_READ: WS_EVENTS.CHAT_READ,
  CONVERSATION_CREATED: WS_EVENTS.CONVERSATION_CREATED,
  CONVERSATION_CLOSED: WS_EVENTS.CONVERSATION_CLOSED,
} as const;

const ANNOUNCEMENT_BATCH_SIZE = 500;
const FCM_DATA_SAFE_BYTES = 3500;

const PUSH_RECIPIENT_SELECT = {
  id: true,
  language: true,
  devices: { select: { token: true, platform: true } },
  notificationSettings: {
    select: {
      pushEnabled: true,
      orderUpdates: true,
      chatMessages: true,
      promotions: true,
      system: true,
      ticketUpdates: true,
      paymentUpdates: true,
    },
  },
} as const;

type PushSettingsShape = {
  pushEnabled: boolean;
  orderUpdates: boolean;
  chatMessages: boolean;
  promotions: boolean;
  system: boolean;
  ticketUpdates: boolean;
  paymentUpdates?: boolean;
};

type PushRecipientContext = {
  id: string;
  language: Language;
  devices: Array<{ token: string; platform?: DevicePlatform }>;
  notificationSettings: PushSettingsShape | null;
};

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly pushService: PushService,
    private readonly socketService: SocketService,
    @Optional()
    @InjectQueue(QUEUES.EVENTS)
    private readonly eventsQueue?: Queue,
  ) {}

  async create(dto: CreateNotificationDto) {
    const pushOptions = this.extractPushOptions(dto);
    const { recipient, skip } = await this.resolveActiveRecipient(
      dto.userId,
      dto.type,
    );
    if (skip) return null;

    if (dto.persist === false) {
      const ephemeral = {
        id: randomUUID(),
        userId: dto.userId,
        title: dto.title,
        titleAr: dto.titleAr ?? null,
        body: dto.body ?? null,
        bodyAr: dto.bodyAr ?? null,
        type: dto.type,
        data: dto.data ?? null,
        isRead: false,
        createdAt: new Date(),
      };

      await this.safeDispatchPush(dto, pushOptions, undefined, recipient);

      return ephemeral;
    }

    const notification = await this.prisma.notification.create({
      data: {
        userId: dto.userId,
        title: dto.title,
        titleAr: dto.titleAr ?? null,
        body: dto.body ?? null,
        bodyAr: dto.bodyAr ?? null,
        type: dto.type,
        data: dto.data,
        isRead: false,
      },
    });

    this.emitSocketNotification(
      dto.userId,
      this.toSocketNotificationPayload(notification),
    );

    await this.safeDispatchPush(dto, pushOptions, notification.id, recipient);

    return notification;
  }

  async createMany(dtos: CreateNotificationDto[]) {
    if (!dtos.length) return [];

    const userIds = [...new Set(dtos.map((d) => d.userId).filter(Boolean))];
    const users = await this.prisma.user.findMany({
      where: { id: { in: userIds }, isBanned: false, deletedAt: null },
      select: PUSH_RECIPIENT_SELECT,
    });

    const userMap = new Map(users.map((u) => [u.id, u]));
    const now = new Date();

    const activeItems = dtos
      .filter((dto) => userMap.has(dto.userId))
      .map((dto) => ({
        dto,
        record: {
          id: randomUUID(),
          userId: dto.userId,
          title: dto.title,
          titleAr: dto.titleAr ?? null,
          body: dto.body ?? null,
          bodyAr: dto.bodyAr ?? null,
          type: dto.type,
          data: dto.data ?? null,
          isRead: false,
          createdAt: now,
        },
      }));

    if (activeItems.length === 0) {
      this.logger.warn(
        `Notifications skipped for all ${userIds.length} user(s): missing, banned, or deleted`,
      );
      return [];
    }

    const persistentRecords = activeItems
      .filter((item) => item.dto.persist !== false)
      .map((item) => item.record);

    if (persistentRecords.length > 0) {
      await this.prisma.notification.createMany({
        data: persistentRecords as Prisma.NotificationCreateManyInput[],
      });

      for (const p of persistentRecords) {
        this.emitSocketNotification(
          p.userId,
          this.toSocketNotificationPayload(p),
        );
      }
    }

    const pushPromises: Promise<unknown>[] = [];
    for (const { dto, record } of activeItems) {
      const user = userMap.get(record.userId);
      if (!user) continue;

      const promise = this.dispatchPushForUser(
        user,
        record.type,
        record.title,
        record.titleAr,
        record.body,
        record.bodyAr,
        record.data,
        this.extractPushOptions(dto),
        dto.persist === false ? undefined : record.id,
      ).catch((err) =>
        this.logger.error(
          `Push dispatch failed for user ${record.userId}: ${(err as Error).message}`,
        ),
      );
      pushPromises.push(promise);
    }

    await Promise.all(pushPromises);
    return activeItems.map((i) => i.record);
  }

  private async resolveActiveRecipient(
    userId: string,
    type: NotificationType,
  ): Promise<{ recipient?: PushRecipientContext; skip: boolean }> {
    if (typeof this.prisma?.user?.findUnique !== 'function') {
      return { skip: false };
    }

    try {
      const user = await this.prisma.user.findUnique({
        where: { id: userId },
        select: {
          ...PUSH_RECIPIENT_SELECT,
          isBanned: true,
          deletedAt: true,
        },
      });

      if (!user || user.isBanned || user.deletedAt) {
        this.logger.warn(
          `User ${userId} missing/banned/deleted, skipping notification (type=${type})`,
        );
        return { skip: true };
      }

      return {
        skip: false,
        recipient: {
          id: user.id ?? userId,
          language: user.language,
          devices: user.devices,
          notificationSettings: user.notificationSettings,
        },
      };
    } catch (err) {
      this.logger.warn(
        `Pre-create user lookup failed for ${userId}; continuing with persistence: ${(err as Error).message}`,
      );
      return { skip: false };
    }
  }

  private async safeDispatchPush(
    dto: CreateNotificationDto,
    options?: PushSendOptions,
    notificationId?: string,
    recipient?: PushRecipientContext,
  ): Promise<void> {
    try {
      if (recipient) {
        await this.dispatchPushForUser(
          recipient,
          dto.type,
          dto.title,
          dto.titleAr ?? null,
          dto.body ?? null,
          dto.bodyAr ?? null,
          dto.data,
          options,
          notificationId,
        );
        return;
      }

      await this.dispatchPush(
        dto.userId,
        dto.type,
        dto.title,
        dto.titleAr ?? null,
        dto.body ?? null,
        dto.bodyAr ?? null,
        dto.data,
        options,
        notificationId,
      );
    } catch (err) {
      this.logger.error(
        `Push dispatch failed for user ${dto.userId}: ${(err as Error).message}`,
      );
    }
  }

  private async dispatchPush(
    userId: string,
    type: NotificationType,
    title: string,
    titleAr: string | null,
    body: string | null,
    bodyAr: string | null,
    data?: Record<string, any>,
    options?: PushSendOptions,
    notificationId?: string,
  ) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: {
        ...PUSH_RECIPIENT_SELECT,
        isBanned: true,
        deletedAt: true,
      },
    });

    if (!user || user.isBanned || user.deletedAt) {
      this.logger.warn(
        `User ${userId} missing/banned/deleted, skipping push (type=${type})`,
      );
      return;
    }

    await this.dispatchPushForUser(
      {
        id: user.id ?? userId,
        language: user.language,
        devices: user.devices,
        notificationSettings: user.notificationSettings,
      },
      type,
      title,
      titleAr,
      body,
      bodyAr,
      data,
      options,
      notificationId,
    );
  }

  private async dispatchPushForUser(
    user: PushRecipientContext,
    type: NotificationType,
    title: string,
    titleAr: string | null,
    body: string | null,
    bodyAr: string | null,
    data?: Record<string, any> | null,
    options?: PushSendOptions,
    notificationId?: string,
  ) {
    if (
      user.notificationSettings &&
      !this.isTypeAllowed(type, user.notificationSettings)
    ) {
      this.logger.log(
        `Push suppressed for user ${user.id}: type ${type} disabled in settings`,
      );
      return;
    }

    const devices = (user.devices ?? []).filter((d) => Boolean(d.token));
    const uniqueTokens = Array.from(new Set(devices.map((d) => d.token)));
    if (!uniqueTokens.length) {
      this.logger.warn(
        `No registered FCM devices for user ${user.id}, skipping push (type=${type})`,
      );
      return;
    }

    const isArabic = user.language === Language.AR;
    const rawPushTitle = this.pickLocalizedText(isArabic, title, titleAr);
    const pushBody =
      this.pickLocalizedText(isArabic, body, bodyAr) || rawPushTitle;
    const sanitizedData = this.buildPushData(
      data,
      {
        title,
        titleAr,
        body,
        bodyAr,
      },
      type,
      notificationId,
    );

    const category =
      sanitizedData?.category ?? this.resolveCategory(type, data);
    const orderNum = sanitizedData?.orderNumber?.trim();
    const pushTitle =
      category === 'OTLOB_CHAT' &&
      orderNum &&
      !rawPushTitle.includes(orderNum)
        ? `${rawPushTitle} • #${orderNum}`
        : rawPushTitle;
    const isBackgroundInteractiveCategory =
      category === 'OTLOB_CHAT' ||
      category === 'OTLOB_DISPATCH' ||
      category === 'OTLOB_ASSIST';
    const isAndroidDataOnlyCategory =
      isBackgroundInteractiveCategory || category === 'OTLOB_ORDER';
    const androidActionTokens = isAndroidDataOnlyCategory
      ? Array.from(
          new Set(
            devices
              .filter((d) => d.platform === DevicePlatform.ANDROID)
              .map((d) => d.token),
          ),
        )
      : [];

    if (androidActionTokens.length > 0) {
      const androidSet = new Set(androidActionTokens);
      const otherTokens = uniqueTokens.filter((t) => !androidSet.has(t));
      const androidActionData: Record<string, string> = {
        ...(sanitizedData ?? {}),
        lang: user.language,
      };
      await Promise.all([
        this.pushService.sendToDevices(
          androidActionTokens,
          pushTitle,
          pushBody,
          androidActionData,
          { ...options, category, dataOnly: true },
        ),
        otherTokens.length > 0
          ? this.pushService.sendToDevices(
              otherTokens,
              pushTitle,
              pushBody,
              sanitizedData,
              { ...options, category },
            )
          : Promise.resolve(),
      ]);
    } else if (
      isBackgroundInteractiveCategory ||
      (options && Object.keys(options).length > 0)
    ) {
      await this.pushService.sendToDevices(
        uniqueTokens,
        pushTitle,
        pushBody,
        sanitizedData,
        { ...options, category },
      );
    } else {
      await this.pushService.sendToDevices(
        uniqueTokens,
        pushTitle,
        pushBody,
        sanitizedData,
      );
    }

    this.logger.log(
      `Push queued → user ${user.id} | type=${type} | lang=${user.language} | ${uniqueTokens.length} device(s)`,
    );
  }

  private extractPushOptions(
    dto: CreateNotificationDto,
  ): PushSendOptions | undefined {
    const options: PushSendOptions = {
      ...(dto.ttlSeconds && dto.ttlSeconds > 0
        ? { ttlSeconds: dto.ttlSeconds }
        : {}),
      ...(dto.collapseKey ? { collapseKey: dto.collapseKey } : {}),
      ...(dto.tag ? { tag: dto.tag } : {}),
    };
    return Object.keys(options).length > 0 ? options : undefined;
  }

  private toSocketNotificationPayload(item: {
    id: string;
    title: string;
    titleAr: string | null;
    body: string | null;
    bodyAr: string | null;
    type: NotificationType;
    data?: unknown;
    createdAt: Date;
  }) {
    return {
      id: item.id,
      title: item.title,
      titleAr: item.titleAr,
      body: item.body,
      bodyAr: item.bodyAr,
      type: item.type,
      data: item.data ?? null,
      createdAt: item.createdAt,
    };
  }

  private emitSocketEvent(
    userId: string,
    event: string,
    payload: unknown,
    context: string,
  ) {
    if (typeof this.socketService?.emitToUser !== 'function') return;
    Promise.resolve(
      this.socketService.emitToUser(userId, event, payload),
    ).catch((err: unknown) =>
      this.logger.error(
        `${context} failed for user ${userId}: ${
          err instanceof Error ? err.message : String(err)
        }`,
      ),
    );
  }

  private emitSocketNotification(userId: string, payload: unknown) {
    this.emitSocketEvent(
      userId,
      SOCKET_EVENTS.NOTIFICATION,
      payload,
      'Socket emit',
    );
  }

  private emitSocketNotificationRead(
    userId: string,
    payload: {
      ids?: string[];
      all?: boolean;
      cleared?: boolean;
      deletedRead?: boolean;
      deletedIds?: string[];
    },
  ) {
    this.emitSocketEvent(
      userId,
      SOCKET_EVENTS.NOTIFICATION_READ,
      payload,
      'Socket read-sync',
    );
  }

  private pickLocalizedText(
    isArabic: boolean,
    en?: string | null,
    ar?: string | null,
  ): string {
    const cleanEn = en?.trim() ?? '';
    const cleanAr = ar?.trim() ?? '';
    if (isArabic) {
      return cleanAr || cleanEn;
    }
    return cleanEn || cleanAr;
  }

  private resolveCategory(
    type: NotificationType,
    data?: Record<string, any> | null,
  ): string {
    switch (type) {
      case NotificationType.CHAT_MESSAGE:
        return 'OTLOB_CHAT';
      case NotificationType.ORDER_UPDATE:
        if (data?.dispatchId) return 'OTLOB_DISPATCH';
        if (data?.action === 'assist_offer') return 'OTLOB_ASSIST';
        return 'OTLOB_ORDER';
      case NotificationType.PAYMENT:
        return 'OTLOB_PAYMENT';
      case NotificationType.TICKET_UPDATE:
        return 'OTLOB_TICKET';
      default:
        return 'OTLOB_GENERAL';
    }
  }

  private buildPushData(
    data: Record<string, any> | null | undefined,
    copy: {
      title?: string | null;
      titleAr?: string | null;
      body?: string | null;
      bodyAr?: string | null;
    },
    type?: NotificationType,
    notificationId?: string,
  ): Record<string, string> | undefined {
    const sanitized = this.sanitizePushData(data) ?? {};
    const title = copy.title?.trim();
    const titleAr = copy.titleAr?.trim();
    const body = copy.body?.trim();
    const bodyAr = copy.bodyAr?.trim();

    if (title && !sanitized.title) sanitized.title = title;
    if (titleAr && !sanitized.titleAr) sanitized.titleAr = titleAr;
    if (body && !sanitized.body) sanitized.body = body;
    if (bodyAr && !sanitized.bodyAr) sanitized.bodyAr = bodyAr;
    if (type && !sanitized.type) sanitized.type = type;
    if (type && !sanitized.category) {
      sanitized.category = this.resolveCategory(type, data);
    }
    if (notificationId && !sanitized.notificationId) {
      sanitized.notificationId = notificationId;
    }

    if (Object.keys(sanitized).length === 0) return undefined;

    if (
      Buffer.byteLength(JSON.stringify(sanitized), 'utf8') > FCM_DATA_SAFE_BYTES
    ) {
      for (const optionalUrlKey of ['mediaUrl', 'senderAvatar'] as const) {
        if (
          Buffer.byteLength(JSON.stringify(sanitized), 'utf8') <=
          FCM_DATA_SAFE_BYTES
        ) {
          break;
        }
        delete sanitized[optionalUrlKey];
      }

      if (
        Buffer.byteLength(JSON.stringify(sanitized), 'utf8') >
        FCM_DATA_SAFE_BYTES
      ) {
        for (const field of ['bodyAr', 'body', 'titleAr', 'title'] as const) {
          const val = sanitized[field];
          if (val && val.length > 160) {
            sanitized[field] = `${val.slice(0, 159)}…`;
          }
          if (
            Buffer.byteLength(JSON.stringify(sanitized), 'utf8') <=
            FCM_DATA_SAFE_BYTES
          ) {
            break;
          }
        }
      }

      if (
        Buffer.byteLength(JSON.stringify(sanitized), 'utf8') >
        FCM_DATA_SAFE_BYTES
      ) {
        const protectedKeys = new Set([
          'id',
          'notificationId',
          'category',
          'kind',
          'route',
          'type',
          'eventType',
          'action',
          'orderId',
          'orderNumber',
          'orderType',
          'status',
          'vendorName',
          'vendorNameAr',
          'conversationId',
          'chatType',
          'messageType',
          'sentAt',
          'requestId',
          'topUpId',
          'dispatchId',
          'ticketId',
          'shiftId',
          'shiftPoolId',
          'breakId',
          'transactionId',
          'vendorId',
          'runId',
          'alertReason',
          'deliveryGroupId',
          'expiresAt',
          'lang',
        ]);
        for (const [key, val] of Object.entries(sanitized)) {
          if (protectedKeys.has(key) || val.length <= 200) continue;
          sanitized[key] = `${val.slice(0, 199)}…`;
          if (
            Buffer.byteLength(JSON.stringify(sanitized), 'utf8') <=
            FCM_DATA_SAFE_BYTES
          ) {
            break;
          }
        }
      }
    }

    return sanitized;
  }

  private sanitizePushData(
    data?: Record<string, unknown> | null,
  ): Record<string, string> | undefined {
    if (!data || typeof data !== 'object') return undefined;
    const entries: Array<[string, string]> = Object.entries(data)
      .filter(([, v]) => v !== undefined && v !== null)
      .map(([k, v]) => [k, typeof v === 'string' ? v : JSON.stringify(v)]);
    return entries.length > 0 ? Object.fromEntries(entries) : undefined;
  }

  private isTypeAllowed(
    type: NotificationType,
    settings: PushSettingsShape,
  ): boolean {
    if (!settings.pushEnabled) return false;

    switch (type) {
      case NotificationType.ORDER_UPDATE:
        return settings.orderUpdates;
      case NotificationType.CHAT_MESSAGE:
        return settings.chatMessages;
      case NotificationType.PROMOTION:
      case NotificationType.ANNOUNCEMENT:
        return settings.promotions;
      case NotificationType.SYSTEM:
        return settings.system;
      case NotificationType.PAYMENT:
        return settings.paymentUpdates ?? settings.system;
      case NotificationType.TICKET_UPDATE:
        return settings.ticketUpdates;
      default:
        return true;
    }
  }

  async list(userId: string, dto: QueryNotificationsDto) {
    const { page = 1, limit = 20, unreadOnly, type } = dto;
    const skip = (page - 1) * limit;

    const where: Prisma.NotificationWhereInput = { userId };
    if (unreadOnly) where.isRead = false;
    if (type) where.type = type;

    const [notifications, total, unreadCount] = await Promise.all([
      this.prisma.notification.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip,
        take: limit,
      }),
      this.prisma.notification.count({ where }),
      this.prisma.notification.count({ where: { userId, isRead: false } }),
    ]);

    return {
      notifications,
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
      unreadCount,
    };
  }

  private async findOwnedNotification(userId: string, notificationId: string) {
    const notification = await this.prisma.notification.findUnique({
      where: { id: notificationId },
    });

    if (!notification) {
      throw new NotFoundException(NotificationErrors.NOT_FOUND);
    }
    if (notification.userId !== userId) {
      throw new ForbiddenException(CommonErrors.FORBIDDEN);
    }

    return notification;
  }

  async getOne(userId: string, notificationId: string) {
    return this.findOwnedNotification(userId, notificationId);
  }

  async getUnreadCount(userId: string): Promise<number> {
    return this.prisma.notification.count({
      where: { userId, isRead: false },
    });
  }

  async markRead(userId: string, dto: MarkNotificationsReadDto) {
    if (dto.ids?.length) {
      const uniqueIds = [...new Set(dto.ids)];
      const owned = await this.prisma.notification.count({
        where: { id: { in: uniqueIds }, userId },
      });
      if (owned !== uniqueIds.length)
        throw new ForbiddenException(CommonErrors.FORBIDDEN);

      const { count } = await this.prisma.notification.updateMany({
        where: { id: { in: uniqueIds }, userId },
        data: { isRead: true },
      });

      if (count > 0) {
        this.emitSocketNotificationRead(userId, { ids: uniqueIds });
      }
      return { marked: count };
    }

    const { count } = await this.prisma.notification.updateMany({
      where: { userId, isRead: false },
      data: { isRead: true },
    });

    if (count > 0) {
      this.emitSocketNotificationRead(userId, { all: true });
    }
    return { marked: count };
  }

  async markOneRead(userId: string, notificationId: string) {
    const notification = await this.findOwnedNotification(
      userId,
      notificationId,
    );

    if (notification.isRead) return notification;

    try {
      const updated = await this.prisma.notification.update({
        where: { id: notificationId },
        data: { isRead: true },
      });
      this.emitSocketNotificationRead(userId, { ids: [notificationId] });
      return updated;
    } catch (err: unknown) {
      if ((err as { code?: string })?.code === 'P2025') {
        throw new NotFoundException(NotificationErrors.NOT_FOUND);
      }
      throw err;
    }
  }

  async markConversationNotificationsRead(
    userId: string,
    conversationId: string,
  ): Promise<{ marked: number }> {
    const unread = await this.prisma.notification.findMany({
      where: {
        userId,
        type: NotificationType.CHAT_MESSAGE,
        isRead: false,
        data: { path: ['conversationId'], equals: conversationId },
      },
      select: { id: true },
    });

    if (unread.length === 0) {
      return { marked: 0 };
    }

    const ids = unread.map((n) => n.id);
    const { count } = await this.prisma.notification.updateMany({
      where: { id: { in: ids }, userId, isRead: false },
      data: { isRead: true },
    });

    if (count > 0) {
      this.emitSocketNotificationRead(userId, { ids });
    }

    return { marked: count };
  }

  async deleteOne(userId: string, notificationId: string) {
    await this.findOwnedNotification(userId, notificationId);

    const { count } = await this.prisma.notification.deleteMany({
      where: { id: notificationId, userId },
    });
    if (count === 0) {
      throw new NotFoundException(NotificationErrors.NOT_FOUND);
    }
    this.emitSocketNotificationRead(userId, { deletedIds: [notificationId] });
    return { deleted: true };
  }

  async deleteAllRead(userId: string) {
    const { count } = await this.prisma.notification.deleteMany({
      where: { userId, isRead: true },
    });
    if (count > 0) {
      this.emitSocketNotificationRead(userId, { deletedRead: true });
    }
    return { deleted: count };
  }

  async deleteAll(userId: string) {
    const { count } = await this.prisma.notification.deleteMany({
      where: { userId },
    });
    if (count > 0) {
      this.emitSocketNotificationRead(userId, { all: true, cleared: true });
    }
    return { deleted: count };
  }

  // ─── Mass Announcements (Cursor-Batched, Locale-Aware, Opt-Out Safe) ───────

  private deterministicUuid(seed: string): string {
    const bytes = createHash('sha256').update(seed).digest();
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    const hex = bytes.subarray(0, 16).toString('hex');
    return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
  }

  async dispatchAnnouncement(dto: DispatchAnnouncementDto) {
    if (!(dto.title?.trim() || dto.titleAr?.trim())) {
      throw new BadRequestException(CommonErrors.VALIDATION_ERROR);
    }
    const broadcastId = randomUUID();
    if (this.eventsQueue) {
      await this.eventsQueue.add(
        EVENT_JOBS.BROADCAST_ANNOUNCEMENT,
        { dto, broadcastId },
        {
          jobId: `announcement_${broadcastId}_start`,
          attempts: 3,
          backoff: { type: 'exponential', delay: 2000 },
        },
      );
      this.logger.log(
        `📢 Queued announcement broadcast ${broadcastId} for audience=${dto.audience}`,
      );
      return { success: true, queued: true, audience: dto.audience };
    }

    await this.processAnnouncementBatch({ dto, broadcastId });
    this.logger.log(
      `📢 Dispatched announcement ${broadcastId} inline for audience=${dto.audience}`,
    );
    return { success: true, queued: false, audience: dto.audience };
  }

  async processAnnouncementBatch(payload: {
    dto: DispatchAnnouncementDto;
    broadcastId?: string;
    cursor?: string;
  }): Promise<{ processed: number; pushed: number }> {
    const { dto } = payload;
    const broadcastId = payload.broadcastId ?? randomUUID();
    let cursor = payload.cursor;
    let totalProcessed = 0;
    let totalPushed = 0;

    const cleanTitle = dto.title?.trim() ?? '';
    const cleanTitleAr = dto.titleAr?.trim() ?? '';
    const cleanBody = dto.body?.trim() ?? '';
    const cleanBodyAr = dto.bodyAr?.trim() ?? '';
    const notificationType = dto.type ?? NotificationType.ANNOUNCEMENT;

    const titleEn = this.pickLocalizedText(false, cleanTitle, cleanTitleAr);
    const bodyEn =
      this.pickLocalizedText(false, cleanBody, cleanBodyAr) || titleEn;
    const titleAr = this.pickLocalizedText(true, cleanTitle, cleanTitleAr);
    const bodyAr =
      this.pickLocalizedText(true, cleanBody, cleanBodyAr) || titleAr;

    const baseData = this.buildPushData(
      {
        type: notificationType,
        kind:
          notificationType === NotificationType.SYSTEM
            ? 'system'
            : 'announcement',
        ...dto.data,
      },
      {
        title: cleanTitle || null,
        titleAr: cleanTitleAr || null,
        body: cleanBody || null,
        bodyAr: cleanBodyAr || null,
      },
      notificationType,
    );

    const roleWhere = this.audienceToUserWhere(dto.audience);

    while (true) {
      const users = await this.prisma.user.findMany({
        where: {
          ...roleWhere,
          isBanned: false,
          deletedAt: null,
          ...(cursor ? { id: { gt: cursor } } : {}),
        },
        orderBy: { id: 'asc' },
        take: ANNOUNCEMENT_BATCH_SIZE,
        select: PUSH_RECIPIENT_SELECT,
      });

      if (users.length === 0) break;
      totalProcessed += users.length;

      const now = new Date();
      const dbPayloads = users.map((u) => ({
        id: this.deterministicUuid(`${broadcastId}:${u.id}`),
        userId: u.id,
        title: titleEn,
        titleAr: cleanTitleAr || null,
        body: cleanBody || cleanBodyAr || null,
        bodyAr: cleanBodyAr || null,
        type: notificationType,
        ...(dto.data ? { data: dto.data } : {}),
        isRead: false,
        createdAt: now,
      }));

      await this.prisma.notification.createMany({
        data: dbPayloads,
        skipDuplicates: true,
      });

      for (const p of dbPayloads) {
        this.emitSocketNotification(
          p.userId,
          this.toSocketNotificationPayload({ ...p, data: dto.data ?? null }),
        );
      }

      const tokensAr: string[] = [];
      const tokensEn: string[] = [];

      for (const u of users) {
        if (
          u.notificationSettings &&
          !this.isTypeAllowed(notificationType, u.notificationSettings)
        ) {
          continue;
        }
        const userTokens = (u.devices ?? [])
          .map((d) => d.token)
          .filter(Boolean);
        if (!userTokens.length) continue;

        if (u.language === Language.AR) {
          tokensAr.push(...userTokens);
        } else {
          tokensEn.push(...userTokens);
        }
      }

      const uniqueAr = Array.from(new Set(tokensAr));
      const uniqueEn = Array.from(new Set(tokensEn));
      totalPushed += uniqueAr.length + uniqueEn.length;

      await Promise.all([
        uniqueAr.length > 0 && titleAr
          ? this.pushService.sendToDevices(uniqueAr, titleAr, bodyAr, baseData)
          : Promise.resolve(),
        uniqueEn.length > 0 && titleEn
          ? this.pushService.sendToDevices(uniqueEn, titleEn, bodyEn, baseData)
          : Promise.resolve(),
      ]);

      if (users.length < ANNOUNCEMENT_BATCH_SIZE) break;

      const nextCursor = users[users.length - 1].id;
      if (this.eventsQueue) {
        await this.eventsQueue.add(
          EVENT_JOBS.BROADCAST_ANNOUNCEMENT,
          { dto, broadcastId, cursor: nextCursor },
          {
            jobId: `announcement_${broadcastId}_${nextCursor}`,
            attempts: 3,
            backoff: { type: 'exponential', delay: 2000 },
          },
        );
        break;
      }

      cursor = nextCursor;
    }

    return { processed: totalProcessed, pushed: totalPushed };
  }

  private audienceToUserWhere(
    audience: AnnouncementAudience,
  ): Prisma.UserWhereInput {
    switch (audience) {
      case AnnouncementAudience.CUSTOMERS:
        return { role: Role.CUSTOMER };
      case AnnouncementAudience.DRIVERS:
        return { role: Role.DRIVER };
      case AnnouncementAudience.VENDORS:
        return { role: Role.VENDOR_MEMBER };
      case AnnouncementAudience.ADMINS:
        return {
          role: { in: [Role.ADMIN, Role.SUPER_ADMIN, Role.DRIVER_MANAGER] },
        };
      case AnnouncementAudience.ALL:
      default:
        return {};
    }
  }
}
