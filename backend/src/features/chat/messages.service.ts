import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  Logger,
} from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import {
  ConversationStatus,
  MessageType,
  Permission,
  Role,
  Prisma,
} from '@prisma/client';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { SendMessageDto, QueryMessagesDto, MarkReadDto } from './dto/chat.dto';
import { JwtAccessPayload } from 'src/common/interfaces/jwt-payload.interface';
import { ChatMessageSentEvent, ChatMessageReadEvent } from 'src/common/events';
import { EVENTS } from 'src/common/events/event-names';
import {
  ChatErrors,
  OrderErrors,
} from 'src/common/constants/response.constants';
import { ChatMediaService } from './media/media.service';

const MEDIA_TYPES = new Set<MessageType>([
  MessageType.IMAGE,
  MessageType.VIDEO,
  MessageType.AUDIO,
]);

// Minimal snapshot of the replied-to message shown inline
const REPLY_TO_INCLUDE = {
  select: {
    id: true,
    type: true,
    text: true,
    mediaUrl: true,
    deletedAt: true,
    sender: {
      select: {
        id: true,
        name: true,
        avatar: true,
        title: true,
        titleAr: true,
      },
    },
  },
};

@Injectable()
export class MessagesService {
  private readonly logger = new Logger(MessagesService.name);
  private systemUserEnsured = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly eventEmitter: EventEmitter2,
    private readonly chatMedia: ChatMediaService,
  ) {}

  private async ensureSystemUserExists(): Promise<void> {
    if (this.systemUserEnsured) return;
    if (typeof this.prisma.user?.upsert === 'function') {
      await this.prisma.user.upsert({
        where: { id: 'system' },
        update: {},
        create: {
          id: 'system',
          name: 'System',
          role: Role.SUPER_ADMIN,
          isBanned: true,
          deletedAt: new Date(),
        },
      });
    }
    this.systemUserEnsured = true;
  }

  private async canManageConversations(
    actorId: string,
    actorRole: Role,
  ): Promise<boolean> {
    if (actorRole === Role.SUPER_ADMIN) return true;
    if (actorRole !== Role.ADMIN) return false;

    const user = await this.prisma.user.findUnique({
      where: { id: actorId },
      select: { permissions: true },
    });

    return (
      !!user &&
      (user.permissions.includes(Permission.MANAGE_CONVERSATIONS) ||
        user.permissions.includes(Permission.MANAGE_TICKETS))
    );
  }

  async send(
    actor: JwtAccessPayload,
    conversationId: string,
    dto: SendMessageDto,
  ) {
    if (dto.type === MessageType.SYSTEM) {
      throw new ForbiddenException(ChatErrors.CANNOT_SEND_SYSTEM_MESSAGE);
    }

    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: {
        participants: true,
        order: { select: { orderNumber: true } },
      },
    });

    if (!conversation)
      throw new NotFoundException(ChatErrors.CONVERSATION_NOT_FOUND);

    const isParticipant = conversation.participants.some(
      (p) => p.userId === actor.sub,
    );
    const isAdmin =
      !isParticipant &&
      (await this.canManageConversations(actor.sub, actor.role));
    const isVendorMember =
      !isParticipant &&
      !isAdmin &&
      (await this.isVendorMemberForConversation(
        actor.sub,
        actor.role,
        conversation.vendorId,
        conversation.orderId,
      ));

    if (!isParticipant && !isAdmin && !isVendorMember) {
      this.logger.warn(
        `Access denied to send message in ${conversationId} for user ${actor.sub} with role ${actor.role}`,
      );
      throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
    }

    if (conversation.status !== ConversationStatus.OPEN) {
      throw new BadRequestException(ChatErrors.CONVERSATION_CLOSED);
    }

    await this.validateMessageContent(dto, conversation, actor);

    if (dto.replyToId) {
      const replyTo = await this.prisma.message.findUnique({
        where: { id: dto.replyToId },
        select: { id: true, conversationId: true, deletedAt: true },
      });

      if (!replyTo || replyTo.conversationId !== conversationId) {
        throw new BadRequestException(ChatErrors.REPLY_TO_NOT_FOUND);
      }

      if (replyTo.deletedAt) {
        throw new BadRequestException(ChatErrors.REPLY_TO_DELETED);
      }
    }

    const message = await this.prisma.$transaction(async (tx) => {
      // Automatically join as participant if they are an authorized vendor member OR admin but not yet in the list
      if (!isParticipant && (isVendorMember || isAdmin)) {
        await tx.conversationParticipant.create({
          data: {
            conversationId,
            userId: actor.sub,
          },
        });
      }

      const msg = await tx.message.create({
        data: {
          conversationId,
          senderId: actor.sub,
          type: dto.type,
          text: dto.text ?? null,
          mediaUrl: dto.mediaUrl ?? null,
          metadata: (dto.metadata as Record<string, any>) ?? undefined,
          replyToId: dto.replyToId ?? null,
        },
        include: {
          sender: {
            select: {
              id: true,
              name: true,
              avatar: true,
              role: true,
              title: true,
              titleAr: true,
              vendorMemberships: {
                select: { role: true },
              },
            },
          },
          replyTo: REPLY_TO_INCLUDE,
        },
      });

      await tx.conversation.update({
        where: { id: conversationId },
        data: { updatedAt: new Date() },
      });

      if (isParticipant) {
        await tx.conversationParticipant.update({
          where: {
            conversationId_userId: { conversationId, userId: actor.sub },
          },
          data: { lastReadAt: msg.createdAt },
        });
      }

      return msg;
    });

    const participantIds = Array.from(
      new Set([...conversation.participants.map((p) => p.userId), actor.sub]),
    );

    const senderRoleToEmit =
      message.sender.vendorMemberships &&
      message.sender.vendorMemberships.length > 0
        ? `VENDOR_${message.sender.vendorMemberships[0].role}`
        : message.sender.role;

    const formatted = this.formatMessage(message);

    this.eventEmitter.emit(
      EVENTS.CHAT_MESSAGE_SENT,
      new ChatMessageSentEvent(
        message.id,
        conversationId,
        actor.sub,
        message.sender.name,
        senderRoleToEmit,
        participantIds,
        message.text,
        message.type,
        message.mediaUrl,
        message.metadata as Record<string, any> | null,
        message.createdAt,
        conversation.type,
        formatted.replyTo,
        message.sender.title ?? null,
        message.sender.titleAr ?? null,
        conversation.orderId ?? null,
        message.sender.avatar ?? null,
        conversation.order?.orderNumber ?? null,
      ),
    );

    this.logger.log(
      `Message sent: ${message.id} [${message.type}] in ${conversationId}`,
    );
    return formatted;
  }

  async sendSystemMessage(
    conversationId: string,
    text: string,
    metadata?: Record<string, any>,
  ) {
    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      select: {
        id: true,
        orderId: true,
        type: true,
        status: true,
        participants: { select: { userId: true } },
      },
    });

    if (!conversation || conversation.status !== ConversationStatus.OPEN)
      return null;

    await this.ensureSystemUserExists();

    const message = await this.prisma.message.create({
      data: {
        conversationId,
        senderId: 'system',
        type: MessageType.SYSTEM,
        text,
        metadata: metadata ?? undefined,
      },
    });

    const participantIds = conversation.participants.map((p) => p.userId);

    this.eventEmitter.emit(
      EVENTS.CHAT_MESSAGE_SENT,
      new ChatMessageSentEvent(
        message.id,
        conversationId,
        'system',
        'System',
        'SYSTEM',
        participantIds,
        text,
        MessageType.SYSTEM,
        null,
        metadata ?? null,
        message.createdAt,
        conversation.type,
        null,
        null,
        null,
        conversation.orderId ?? null,
      ),
    );

    return this.formatMessage(message);
  }

  async sendAutoReply(senderId: string, conversationId: string, text: string) {
    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: {
        participants: true,
        order: { select: { orderNumber: true } },
      },
    });

    if (!conversation) return null;

    const message = await this.prisma.message.create({
      data: {
        conversationId,
        senderId,
        type: MessageType.TEXT,
        text,
      },
      include: {
        sender: {
          select: {
            id: true,
            name: true,
            avatar: true,
            role: true,
            title: true,
            titleAr: true,
            vendorMemberships: {
              select: { role: true },
            },
          },
        },
      },
    });

    await this.prisma.conversation.update({
      where: { id: conversationId },
      data: { updatedAt: new Date() },
    });

    const participantIds = Array.from(
      new Set([...conversation.participants.map((p) => p.userId), senderId]),
    );

    const senderRoleToEmit =
      message.sender.vendorMemberships &&
      message.sender.vendorMemberships.length > 0
        ? `VENDOR_${message.sender.vendorMemberships[0].role}`
        : message.sender.role;

    this.eventEmitter.emit(
      EVENTS.CHAT_MESSAGE_SENT,
      new ChatMessageSentEvent(
        message.id,
        conversationId,
        senderId,
        message.sender.name,
        senderRoleToEmit,
        participantIds,
        message.text,
        message.type,
        null,
        null,
        message.createdAt,
        conversation.type,
        null,
        message.sender.title ?? null,
        message.sender.titleAr ?? null,
        conversation.orderId ?? null,
        message.sender.avatar ?? null,
        conversation.order?.orderNumber ?? null,
      ),
    );

    return this.formatMessage(message);
  }

  async list(
    actor: JwtAccessPayload,
    conversationId: string,
    dto: QueryMessagesDto,
  ) {
    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: { participants: true },
    });

    if (!conversation)
      throw new NotFoundException(ChatErrors.CONVERSATION_NOT_FOUND);

    const isParticipant = conversation.participants.some(
      (p) => p.userId === actor.sub,
    );
    const isAdmin =
      !isParticipant &&
      (await this.canManageConversations(actor.sub, actor.role));
    const isVendorMember =
      !isParticipant &&
      !isAdmin &&
      (await this.isVendorMemberForConversation(
        actor.sub,
        actor.role,
        conversation.vendorId,
        conversation.orderId,
      ));

    if (!isParticipant && !isAdmin && !isVendorMember) {
      this.logger.warn(
        `Access denied to list messages in ${conversationId} for user ${actor.sub} with role ${actor.role}`,
      );
      throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
    }

    const { before, limit = 30 } = dto;

    let cursorFilter: Prisma.MessageWhereInput = {};
    if (before) {
      const cursorMsg = await this.prisma.message.findUnique({
        where: { id: before },
        select: { createdAt: true },
      });
      if (cursorMsg) {
        cursorFilter = { createdAt: { lt: cursorMsg.createdAt } };
      }
    }

    const messages = await this.prisma.message.findMany({
      where: {
        conversationId,
        deletedAt: null,
        ...cursorFilter,
      },
      orderBy: { createdAt: 'desc' },
      take: limit,
      include: {
        sender: {
          select: {
            id: true,
            name: true,
            avatar: true,
            role: true,
            title: true,
            titleAr: true,
            vendorMemberships: {
              select: { role: true },
            },
          },
        },
        replyTo: REPLY_TO_INCLUDE,
      },
    });

    const ordered = [...messages].reverse();
    const myParticipant = conversation.participants.find(
      (p) => p.userId === actor.sub,
    );

    const otherParticipants = conversation.participants.filter(
      (p) => p.userId !== actor.sub,
    );
    const latestOtherReadAt =
      otherParticipants
        .map((p) => p.lastReadAt)
        .filter((d): d is Date => d !== null)
        .sort((a, b) => b.getTime() - a.getTime())[0] ?? null;

    return {
      messages: ordered.map((m) => ({
        ...this.formatMessage(m),
        isRead: latestOtherReadAt ? m.createdAt <= latestOtherReadAt : false,
      })),
      hasMore: messages.length === limit,
      nextCursor:
        messages.length === limit ? messages[messages.length - 1].id : null,
      myLastReadAt: myParticipant?.lastReadAt ?? null,
    };
  }

  async markRead(
    actor: JwtAccessPayload,
    conversationId: string,
    dto: MarkReadDto,
  ) {
    const participant = await this.prisma.conversationParticipant.findUnique({
      where: { conversationId_userId: { conversationId, userId: actor.sub } },
    });

    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      select: {
        vendorId: true,
        orderId: true,
        participants: { select: { userId: true } },
      },
    });

    if (!conversation) {
      throw new NotFoundException(ChatErrors.CONVERSATION_NOT_FOUND);
    }

    const isAdmin =
      !participant &&
      (await this.canManageConversations(actor.sub, actor.role));
    const isVendorMember =
      !participant &&
      !isAdmin &&
      (await this.isVendorMemberForConversation(
        actor.sub,
        actor.role,
        conversation?.vendorId ?? null,
        conversation?.orderId ?? null,
      ));

    if (!participant && !isAdmin && !isVendorMember) {
      this.logger.warn(
        `Access denied to markRead in ${conversationId} for user ${actor.sub} with role ${actor.role}`,
      );
      throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
    }

    if (isAdmin && !isVendorMember && !participant) {
      return { lastReadAt: new Date() };
    }

    let readAt = new Date();

    if (dto.lastReadMessageId) {
      const msg = await this.prisma.message.findUnique({
        where: { id: dto.lastReadMessageId },
        select: { createdAt: true, conversationId: true },
      });
      if (!msg || msg.conversationId !== conversationId) {
        throw new BadRequestException(ChatErrors.INVALID_MESSAGE_ID);
      }
      readAt = msg.createdAt;
    }

    if (participant) {
      await this.prisma.conversationParticipant.update({
        where: { conversationId_userId: { conversationId, userId: actor.sub } },
        data: { lastReadAt: readAt },
      });
    } else {
      await this.prisma.conversationParticipant.create({
        data: {
          conversationId,
          userId: actor.sub,
          lastReadAt: readAt,
        },
      });
    }

    const participantIds = Array.from(
      new Set([
        ...(conversation?.participants.map((p) => p.userId) ?? []),
        actor.sub,
      ]),
    );

    this.eventEmitter.emit(
      EVENTS.CHAT_MESSAGE_READ,
      new ChatMessageReadEvent(
        conversationId,
        actor.sub,
        participantIds,
        readAt,
        dto.lastReadMessageId ?? null,
      ),
    );

    return { lastReadAt: readAt };
  }

  async deleteMessage(
    actor: JwtAccessPayload,
    conversationId: string,
    messageId: string,
  ) {
    const message = await this.prisma.message.findUnique({
      where: { id: messageId },
      select: {
        id: true,
        conversationId: true,
        senderId: true,
        deletedAt: true,
        type: true,
      },
    });

    if (
      !message ||
      message.deletedAt ||
      message.conversationId !== conversationId
    ) {
      throw new NotFoundException(ChatErrors.MESSAGE_NOT_FOUND);
    }

    if (message.type === MessageType.SYSTEM) {
      throw new ForbiddenException(ChatErrors.CANNOT_DELETE_SYSTEM_MESSAGE);
    }

    const isAdmin = await this.canManageConversations(actor.sub, actor.role);
    if (message.senderId !== actor.sub && !isAdmin) {
      throw new ForbiddenException(ChatErrors.NOT_MESSAGE_SENDER);
    }

    await this.prisma.message.update({
      where: { id: messageId },
      data: { deletedAt: new Date() },
    });

    return { deleted: true };
  }

  async updateMessage(
    actor: JwtAccessPayload,
    conversationId: string,
    messageId: string,
    dto: { text: string },
  ) {
    const message = await this.prisma.message.findUnique({
      where: { id: messageId },
      select: {
        id: true,
        conversationId: true,
        senderId: true,
        type: true,
        deletedAt: true,
      },
    });

    if (
      !message ||
      message.deletedAt ||
      message.conversationId !== conversationId
    ) {
      throw new NotFoundException(ChatErrors.MESSAGE_NOT_FOUND);
    }

    if (message.type !== MessageType.TEXT) {
      throw new BadRequestException(ChatErrors.ONLY_TEXT_CAN_BE_EDITED);
    }

    const isAdmin = await this.canManageConversations(actor.sub, actor.role);
    if (message.senderId !== actor.sub && !isAdmin) {
      throw new ForbiddenException(ChatErrors.NOT_MESSAGE_SENDER);
    }

    const updated = await this.prisma.message.update({
      where: { id: messageId },
      data: { text: dto.text },
      include: {
        sender: {
          select: {
            id: true,
            name: true,
            avatar: true,
            role: true,
            title: true,
            titleAr: true,
            vendorMemberships: {
              select: { role: true },
            },
          },
        },
        replyTo: REPLY_TO_INCLUDE,
      },
    });

    return this.formatMessage(updated);
  }

  async uploadMedia(
    actor: JwtAccessPayload,
    conversationId: string,
    file: Express.Multer.File,
  ) {
    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: { participants: true },
    });

    if (!conversation)
      throw new NotFoundException(ChatErrors.CONVERSATION_NOT_FOUND);

    const isParticipant = conversation.participants.some(
      (p) => p.userId === actor.sub,
    );
    const isAdmin =
      !isParticipant &&
      (await this.canManageConversations(actor.sub, actor.role));
    const isVendorMember =
      !isParticipant &&
      !isAdmin &&
      (await this.isVendorMemberForConversation(
        actor.sub,
        actor.role,
        conversation.vendorId,
        conversation.orderId,
      ));

    if (!isParticipant && !isAdmin && !isVendorMember) {
      throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
    }

    if (conversation.status !== ConversationStatus.OPEN) {
      throw new BadRequestException(ChatErrors.CONVERSATION_CLOSED);
    }

    const result = await this.chatMedia.uploadChatMedia(file, conversationId);
    const thumbnailUrl = result.mediaUrl.endsWith('.webp')
      ? result.mediaUrl.replace(/\.webp$/, '_thumb.webp')
      : undefined;
    return { url: result.mediaUrl, thumbnailUrl };
  }

  async getUnreadCount(userId: string): Promise<number> {
    // Single round-trip: per-participant lastReadAt joined inline instead of
    // one COUNT query per conversation.
    const rows = await this.prisma.$queryRaw<Array<{ count: number }>>`
      SELECT COUNT(*)::int AS count
      FROM messages m
      JOIN conversation_participants cp
        ON cp."conversationId" = m."conversationId"
        AND cp."userId" = ${userId}
      JOIN conversations c ON c.id = m."conversationId"
      WHERE m."senderId" <> ${userId}
        AND m."deletedAt" IS NULL
        AND m."type" <> 'SYSTEM'
        AND c."status" <> 'ARCHIVED'
        AND m."createdAt" > COALESCE(cp."lastReadAt", TIMESTAMP '1970-01-01 00:00:00+00')
    `;
    return rows[0]?.count ?? 0;
  }

  private async validateMessageContent(
    dto: SendMessageDto,
    conversation: { vendorId: string | null; orderId: string | null },
    actor: JwtAccessPayload,
  ) {
    if (dto.type === MessageType.TEXT && !dto.text?.trim()) {
      throw new BadRequestException(ChatErrors.TEXT_REQUIRED);
    }

    if (MEDIA_TYPES.has(dto.type) && !dto.mediaUrl) {
      throw new BadRequestException(ChatErrors.MEDIA_URL_REQUIRED);
    }

    if (dto.type === MessageType.LOCATION) {
      const meta = dto.metadata as Record<string, unknown> | undefined;
      const hasLatLng =
        typeof meta?.lat === 'number' &&
        Number.isFinite(meta.lat) &&
        typeof meta?.lng === 'number' &&
        Number.isFinite(meta.lng);
      const hasLocationTuple =
        Array.isArray(meta?.location) &&
        meta.location.length === 2 &&
        typeof meta.location[0] === 'number' &&
        Number.isFinite(meta.location[0]) &&
        typeof meta.location[1] === 'number' &&
        Number.isFinite(meta.location[1]);
      if (!hasLatLng && !hasLocationTuple) {
        throw new BadRequestException(ChatErrors.LOCATION_REQUIRED);
      }
    }

    if (dto.type === MessageType.PRODUCT) {
      const canSendOffer =
        actor.role === Role.VENDOR_MEMBER ||
        actor.role === Role.ADMIN ||
        actor.role === Role.SUPER_ADMIN;
      if (!canSendOffer) {
        throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
      }

      const meta = dto.metadata as Record<string, unknown> | undefined;
      const rawItems = Array.isArray(meta?.items)
        ? (meta!.items as Array<Record<string, unknown>>)
        : null;
      const product = meta?.product as Record<string, unknown> | undefined;

      const validateOfferEntry = async (entry: Record<string, unknown>) => {
        const resolvedName =
          typeof entry?.name === 'string' && entry.name.trim()
            ? entry.name.trim()
            : typeof entry?.nameAr === 'string' && entry.nameAr.trim()
              ? entry.nameAr.trim()
              : '';

        const price = entry?.price;
        const rawQty = entry?.quantity ?? entry?.maxQuantity ?? 1;
        const qty = Number(rawQty);
        const selectedUnit =
          typeof entry?.selectedUnit === 'string' && entry.selectedUnit.trim()
            ? entry.selectedUnit.trim()
            : 'package';

        const isInvalid =
          !entry ||
          !resolvedName ||
          resolvedName.length > 200 ||
          typeof price !== 'number' ||
          !Number.isFinite(price) ||
          !Number.isInteger(price) ||
          price < 0 ||
          price > 10_000_000 ||
          !Number.isInteger(qty) ||
          qty < 1 ||
          qty > 99 ||
          (selectedUnit !== 'package' && selectedUnit !== 'strip');

        if (isInvalid) {
          throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
        }

        const referencedProductId =
          typeof entry.productId === 'string' && entry.productId.trim()
            ? entry.productId.trim()
            : typeof entry.id === 'string' && entry.id.trim()
              ? entry.id.trim()
              : null;

        const referencedVariantId =
          typeof entry.variantId === 'string' && entry.variantId.trim()
            ? entry.variantId.trim()
            : null;
        const rawOptionIds = Array.isArray(entry.optionIds)
          ? entry.optionIds.filter(
              (o): o is string => typeof o === 'string' && o.trim().length > 0,
            )
          : [];

        if (!referencedProductId) {
          if (referencedVariantId || rawOptionIds.length > 0) {
            throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
          }
          return;
        }

        // Only trust product cards that reference an existing, live product owned
        // by the conversation's vendor (when known). A fabricated id is rejected.
        const existing = await this.prisma.product.findFirst({
          where: { id: referencedProductId, deletedAt: null },
          select: {
            id: true,
            vendorId: true,
            hasVariants: true,
            sellByStrip: true,
            stripsPerPackage: true,
            variants: {
              where: { isActive: true },
              select: {
                id: true,
                optionGroups: {
                  select: {
                    id: true,
                    isRequired: true,
                    minSelect: true,
                    maxSelect: true,
                    options: {
                      where: { isActive: true },
                      select: { id: true },
                    },
                  },
                },
              },
            },
            optionGroups: {
              select: {
                id: true,
                isRequired: true,
                minSelect: true,
                maxSelect: true,
                options: {
                  where: { isActive: true },
                  select: { id: true },
                },
              },
            },
          },
        });

        if (!existing) {
          throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
        }

        if (conversation.vendorId) {
          if (existing.vendorId !== conversation.vendorId) {
            throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
          }
        } else if (conversation.orderId) {
          const participant =
            await this.prisma.orderVendorFulfillment.findFirst({
              where: {
                orderId: conversation.orderId,
                vendorId: existing.vendorId,
              },
              select: { id: true },
            });
          if (!participant) {
            throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
          }
        }

        if (
          selectedUnit === 'strip' &&
          (!existing.sellByStrip || Number(existing.stripsPerPackage ?? 0) < 2)
        ) {
          throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
        }

        const activeVariants = existing.variants ?? [];
        let matchedVariant: (typeof activeVariants)[number] | null = null;
        if (referencedVariantId) {
          matchedVariant =
            activeVariants.find((v) => v.id === referencedVariantId) ?? null;
          if (!matchedVariant) {
            throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
          }
        } else if (existing.hasVariants) {
          throw new BadRequestException(OrderErrors.VARIANT_SELECTION_REQUIRED);
        }

        if (rawOptionIds.length > 0 || (existing.optionGroups?.length ?? 0) > 0 || (matchedVariant?.optionGroups?.length ?? 0) > 0) {
          const allGroups = [
            ...(existing.optionGroups ?? []),
            ...(matchedVariant?.optionGroups ?? []),
          ];
          const validOptionGroupMap = new Map<string, string>();
          const picksByGroup = new Map<string, number>();
          for (const g of allGroups) {
            picksByGroup.set(g.id, 0);
            for (const o of g.options ?? []) {
              validOptionGroupMap.set(o.id, g.id);
            }
          }
          const uniqueOptionIds = Array.from(new Set(rawOptionIds));
          for (const optId of uniqueOptionIds) {
            const gId = validOptionGroupMap.get(optId);
            if (!gId) {
              throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
            }
            picksByGroup.set(gId, (picksByGroup.get(gId) ?? 0) + 1);
          }
          for (const g of allGroups) {
            const count = picksByGroup.get(g.id) ?? 0;
            const minimum = g.isRequired
              ? Math.max(1, g.minSelect)
              : g.minSelect;
            if (count < minimum || count > g.maxSelect) {
              throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
            }
          }
        }
      };

      if (rawItems !== null) {
        if (rawItems.length === 0 || rawItems.length > 30) {
          throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
        }
        for (const entry of rawItems) {
          await validateOfferEntry(entry);
        }
        if (product) {
          const summaryName =
            typeof product.name === 'string' && product.name.trim()
              ? product.name.trim()
              : typeof product.nameAr === 'string' && product.nameAr.trim()
                ? product.nameAr.trim()
                : '';
          if (
            !summaryName ||
            typeof product.price !== 'number' ||
            !Number.isFinite(product.price) ||
            !Number.isInteger(product.price) ||
            product.price < 0 ||
            product.price > 10_000_000
          ) {
            throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
          }
        }
      } else {
        if (!product) {
          throw new BadRequestException(OrderErrors.INVALID_PRODUCT_MESSAGE);
        }
        await validateOfferEntry(product);
      }
    }
  }

  private formatMessage(messageRaw: unknown) {
    const message = messageRaw as {
      id: string;
      conversationId: string;
      type: string;
      text: string | null;
      mediaUrl: string | null;
      metadata: Prisma.JsonValue;
      createdAt: Date;
      deletedAt: Date | null;
      sender: {
        id: string;
        name: string;
        avatar: string | null;
        role: string;
        title?: string | null;
        titleAr?: string | null;
        vendorMemberships: { role: string }[];
      } | null;
      replyTo: {
        id: string;
        type: string;
        text: string | null;
        mediaUrl: string | null;
        deletedAt: Date | null;
        sender: {
          id: string;
          name: string;
          avatar: string | null;
          title?: string | null;
          titleAr?: string | null;
        } | null;
      } | null;
    };
    return {
      id: message.id,
      conversationId: message.conversationId,
      type: message.type,
      text: message.text,
      mediaUrl: message.mediaUrl,
      metadata: message.metadata,
      sender: message.sender
        ? {
            id: message.sender.id,
            name: message.sender.name,
            avatar: message.sender.avatar,
            role:
              message.sender.vendorMemberships &&
              message.sender.vendorMemberships.length > 0
                ? `VENDOR_${message.sender.vendorMemberships[0].role}`
                : message.sender.role,
            title: message.sender.title ?? null,
            titleAr: message.sender.titleAr ?? null,
          }
        : null,
      replyTo: message.replyTo
        ? {
            id: message.replyTo.id,
            type: message.replyTo.type,
            text: message.replyTo.deletedAt ? null : message.replyTo.text,
            mediaUrl: message.replyTo.deletedAt
              ? null
              : message.replyTo.mediaUrl,
            deleted: !!message.replyTo.deletedAt,
            sender: message.replyTo.sender
              ? {
                  id: message.replyTo.sender.id,
                  name: message.replyTo.sender.name,
                  avatar: message.replyTo.sender.avatar,
                  title: message.replyTo.sender.title ?? null,
                  titleAr: message.replyTo.sender.titleAr ?? null,
                }
              : null,
          }
        : null,
      isSystem: message.type === MessageType.SYSTEM,
      createdAt: message.createdAt,
      deletedAt: message.deletedAt ?? null,
    };
  }

  private async isVendorMemberForConversation(
    userId: string,
    role: string,
    conversationVendorId: string | null,
    orderId?: string | null,
  ): Promise<boolean> {
    if (role !== Role.VENDOR_MEMBER) {
      return false;
    }

    if (conversationVendorId) {
      const membership = await this.prisma.vendorMember.findUnique({
        where: {
          vendorId_userId: {
            vendorId: conversationVendorId,
            userId,
          },
        },
      });
      if (!membership) return false;
      if (!membership.branchId || membership.role === 'OWNER') return true;

      if (orderId) {
        const fulfillments = await this.prisma.orderVendorFulfillment.findMany({
          where: { orderId, vendorId: conversationVendorId },
          select: { vendorBranchId: true },
        });
        const orderBranchIds = fulfillments
          .map((f) => f.vendorBranchId)
          .filter((b): b is string => !!b);
        if (
          orderBranchIds.length > 0 &&
          !orderBranchIds.includes(membership.branchId)
        ) {
          return false;
        }
      }

      return true;
    }

    // Combined multi-vendor order conversation has conversationVendorId == null.
    // Allow any member/owner/branch member belonging to at least one portion.
    if (!orderId) return false;
    const [memberships, fulfillments] = await Promise.all([
      this.prisma.vendorMember.findMany({
        where: { userId },
        select: { vendorId: true, branchId: true, role: true },
      }),
      this.prisma.orderVendorFulfillment.findMany({
        where: { orderId },
        select: { vendorId: true, vendorBranchId: true },
      }),
    ]);

    return fulfillments.some((f) =>
      memberships.some(
        (m) =>
          m.vendorId === f.vendorId &&
          (m.role === 'OWNER' ||
            !m.branchId ||
            !f.vendorBranchId ||
            m.branchId === f.vendorBranchId),
      ),
    );
  }
}
