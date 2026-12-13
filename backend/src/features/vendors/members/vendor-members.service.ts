import {
  Injectable,
  NotFoundException,
  ConflictException,
  ForbiddenException,
  BadRequestException,
  Logger,
  Optional,
} from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { PrismaService } from '../../../infrastructure/prisma/prisma.service';
import {
  AddVendorMemberDto,
  UpdateVendorMemberRoleDto,
} from './dto/vendor-member.dto';
import {
  AuthErrors,
  CommonSuccess,
  UserErrors,
  VendorMemberErrors,
} from '../../../common/constants/response.constants';
import {
  ConversationType,
  Language,
  Prisma,
  Role,
  VendorMemberRole,
} from '@prisma/client';
import { ChatConversationClosedEvent } from '../../../common/events';
import { EVENTS } from '../../../common/events/event-names';
import { assertVendorExists } from '../helpers/vendor-lookup.helper';

const MEMBER_USER_SELECT = {
  id: true,
  name: true,
  email: true,
  phone: true,
  avatar: true,
  title: true,
  titleAr: true,
  isEmailVerified: true,
} as const;

type ResolvedTargetUser =
  | {
      kind: 'existing';
      user: { id: string; phone: string | null; role: Role };
    }
  | {
      kind: 'create';
      email: string;
      phone: string;
      name: string;
    };

@Injectable()
export class VendorMembersService {
  private readonly logger = new Logger(VendorMembersService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly eventEmitter?: EventEmitter2,
  ) {}

  private assertActorCanManageRoles(
    actorVendorRole: VendorMemberRole | undefined,
    targetRoles: VendorMemberRole[],
  ) {
    // undefined means platform SUPER_ADMIN or ADMIN with MANAGE_VENDORS bypass.
    if (!actorVendorRole || actorVendorRole === VendorMemberRole.OWNER) {
      return;
    }

    if (actorVendorRole === VendorMemberRole.MANAGER) {
      if (targetRoles.includes(VendorMemberRole.OWNER)) {
        throw new ForbiddenException(
          VendorMemberErrors.INSUFFICIENT_PERMISSIONS,
        );
      }
      return;
    }

    // STAFF or any other non-manager vendor role cannot mutate memberships.
    throw new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS);
  }

  private normalizePhone(raw?: string | null): string | null {
    const trimmed = (raw ?? '').trim().replace(/[\s\-()]/g, '');
    if (!trimmed) return null;
    if (/^01[0125]\d{8}$/.test(trimmed)) {
      return `+20${trimmed.slice(1)}`;
    }
    if (/^201[0125]\d{8}$/.test(trimmed)) {
      return `+${trimmed}`;
    }
    return trimmed;
  }

  private buildTitleUpdateData(dto: {
    title?: string | null;
    titleAr?: string | null;
  }): { title?: string | null; titleAr?: string | null } | null {
    const data: { title?: string | null; titleAr?: string | null } = {};
    if (dto.title !== undefined) {
      const trimmed = dto.title?.trim() ?? '';
      data.title = trimmed.length > 0 ? trimmed : null;
    }
    if (dto.titleAr !== undefined) {
      const trimmedAr = dto.titleAr?.trim() ?? '';
      data.titleAr = trimmedAr.length > 0 ? trimmedAr : null;
    }
    return Object.keys(data).length > 0 ? data : null;
  }

  private async resolveTargetUser(
    dto: AddVendorMemberDto,
  ): Promise<ResolvedTargetUser> {
    if (dto.userId) {
      const byId = await this.prisma.user.findFirst({
        where: { id: dto.userId, deletedAt: null },
        select: { id: true, phone: true, role: true },
      });
      if (!byId) throw new NotFoundException(VendorMemberErrors.USER_NOT_FOUND);
      return { kind: 'existing', user: byId };
    }

    const normalizedEmail = dto.email?.trim().toLowerCase() || null;
    const normalizedPhone = this.normalizePhone(dto.phone);

    if (!normalizedEmail && !normalizedPhone) {
      throw new NotFoundException(VendorMemberErrors.USER_NOT_FOUND);
    }

    const [byEmail, byPhone] = await Promise.all([
      normalizedEmail
        ? this.prisma.user.findFirst({
            where: {
              email: { equals: normalizedEmail, mode: 'insensitive' },
              deletedAt: null,
            },
            select: { id: true, phone: true, role: true },
          })
        : Promise.resolve(null),
      normalizedPhone
        ? this.prisma.user.findFirst({
            where: {
              phone: { in: [normalizedPhone, dto.phone!.trim()] },
              deletedAt: null,
            },
            select: { id: true, phone: true, role: true },
          })
        : Promise.resolve(null),
    ]);

    if (byEmail && byPhone && byEmail.id !== byPhone.id) {
      throw new ConflictException(UserErrors.PHONE_ALREADY_EXISTS);
    }

    const resolved = byEmail ?? byPhone;
    if (resolved) {
      return { kind: 'existing', user: resolved };
    }

    if (normalizedEmail && normalizedPhone) {
      const localPart = normalizedEmail.split('@')[0]?.trim() || 'Team Member';
      return {
        kind: 'create',
        email: normalizedEmail,
        phone: normalizedPhone,
        name: localPart,
      };
    }

    throw new NotFoundException(VendorMemberErrors.USER_NOT_FOUND);
  }

  // ─── List all members of a vendor ─────────────────────────────────────────

  async findAll(vendorId: string) {
    await assertVendorExists(this.prisma, vendorId);

    return this.prisma.vendorMember.findMany({
      where: { vendorId },
      orderBy: { createdAt: 'asc' },
      include: {
        user: {
          select: MEMBER_USER_SELECT,
        },
      },
    });
  }

  // ─── Add a new member ─────────────────────────────────────────────────────
  // Only OWNER, MANAGER (cannot add OWNER), or admin with MANAGE_VENDORS may
  // add members. When the email+phone do not belong to an existing user yet,
  // an unverified VENDOR_MEMBER account (password: null) is created so the
  // employee can activate it via email verification code on first sign-up.

  async addMember(
    vendorId: string,
    dto: AddVendorMemberDto,
    actorVendorRole?: VendorMemberRole,
  ) {
    this.assertActorCanManageRoles(actorVendorRole, [dto.role]);
    await assertVendorExists(this.prisma, vendorId);

    const target = await this.resolveTargetUser(dto);

    if (dto.branchId) {
      const branch = await this.prisma.vendorBranch.findFirst({
        where: { id: dto.branchId, vendorId },
        select: { id: true },
      });
      if (!branch)
        throw new BadRequestException(VendorMemberErrors.BRANCH_NOT_FOUND);
    }

    if (target.kind === 'existing') {
      const existing = await this.prisma.vendorMember.findUnique({
        where: { vendorId_userId: { vendorId, userId: target.user.id } },
      });
      if (existing)
        throw new ConflictException(VendorMemberErrors.ALREADY_MEMBER);
    }

    const normalizedPhone = this.normalizePhone(dto.phone);
    const titleData = this.buildTitleUpdateData(dto);

    let existingUserUpdateData: {
      title?: string | null;
      titleAr?: string | null;
      phone?: string;
      role?: Role;
    } | null = null;

    if (target.kind === 'existing') {
      const data: {
        title?: string | null;
        titleAr?: string | null;
        phone?: string;
        role?: Role;
      } = {
        ...(titleData ?? {}),
      };

      if (target.user.role === Role.CUSTOMER) {
        data.role = Role.VENDOR_MEMBER;
      }

      if (!target.user.phone && normalizedPhone) {
        const phoneTaken = await this.prisma.user.findFirst({
          where: {
            phone: normalizedPhone,
            deletedAt: null,
            id: { not: target.user.id },
          },
          select: { id: true },
        });
        if (!phoneTaken) {
          data.phone = normalizedPhone;
        }
      }

      if (Object.keys(data).length > 0) {
        existingUserUpdateData = data;
      }
    }

    try {
      const member = await this.prisma.$transaction(async (tx) => {
        let userId: string;

        if (target.kind === 'create') {
          const created = await tx.user.create({
            data: {
              email: target.email,
              phone: target.phone,
              name: target.name,
              role: Role.VENDOR_MEMBER,
              language: Language.AR,
              password: null,
              isEmailVerified: false,
              isPhoneVerified: false,
              ...(titleData ?? {}),
            },
            select: { id: true },
          });
          userId = created.id;
        } else {
          userId = target.user.id;
          if (existingUserUpdateData) {
            await tx.user.update({
              where: { id: userId },
              data: existingUserUpdateData,
            });
          }
        }

        return tx.vendorMember.create({
          data: {
            vendorId,
            userId,
            role: dto.role,
            branchId: dto.branchId ?? null,
          },
          include: {
            user: {
              select: MEMBER_USER_SELECT,
            },
          },
        });
      });

      this.logger.log(
        `Member added to vendor ${vendorId}: user ${member.userId} as ${dto.role}${target.kind === 'create' ? ' (invited unverified)' : ''}`,
      );

      return member;
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        const uniqueTarget = String(
          (error.meta as { target?: string | string[] } | undefined)?.target ??
            '',
        );
        if (uniqueTarget.includes('phone')) {
          throw new ConflictException(UserErrors.PHONE_ALREADY_EXISTS);
        }
        throw new ConflictException(AuthErrors.USER_EXISTS);
      }
      throw error;
    }
  }

  private async pruneMemberConversationAccess(
    tx: Prisma.TransactionClient,
    params: {
      vendorId: string;
      userId: string;
      fullRemoval: boolean;
      allowedBranchId?: string | null;
    },
  ): Promise<string[]> {
    const participantRepo = (tx as unknown as {
      conversationParticipant?: {
        findMany?: (args: Prisma.ConversationParticipantFindManyArgs) => Promise<
          Array<{ conversationId: string }>
        >;
        deleteMany?: (
          args: Prisma.ConversationParticipantDeleteManyArgs,
        ) => Promise<{ count: number }>;
      };
    }).conversationParticipant;

    if (typeof participantRepo?.deleteMany !== 'function') {
      return [];
    }

    const otherMemberships =
      typeof tx.vendorMember?.findMany === 'function'
        ? await tx.vendorMember.findMany({
            where: {
              userId: params.userId,
              vendorId: { not: params.vendorId },
            },
            select: { vendorId: true },
          })
        : [];
    const otherVendorIds = Array.from(
      new Set(otherMemberships.map((m) => m.vendorId)),
    );

    let where: Prisma.ConversationParticipantWhereInput | null = null;

    if (params.fullRemoval) {
      where = {
        userId: params.userId,
        conversation: {
          OR: [
            { vendorId: params.vendorId },
            { supportTicket: { vendorId: params.vendorId } },
            {
              order: {
                vendorFulfillments: {
                  some: { vendorId: params.vendorId },
                  ...(otherVendorIds.length > 0
                    ? { none: { vendorId: { in: otherVendorIds } } }
                    : {}),
                },
              },
            },
          ],
          NOT: {
            OR: [
              { order: { customer: { userId: params.userId } } },
              { supportTicket: { creatorId: params.userId } },
              {
                type: { not: ConversationType.ORDER },
                creatorId: params.userId,
              },
            ],
          },
        },
      };
    } else if (params.allowedBranchId) {
      where = {
        userId: params.userId,
        conversation: {
          type: ConversationType.ORDER,
          order: {
            vendorFulfillments: {
              some: {
                vendorId: params.vendorId,
                vendorBranchId: { not: null },
              },
              none: {
                OR: [
                  { vendorId: params.vendorId, vendorBranchId: null },
                  {
                    vendorId: params.vendorId,
                    vendorBranchId: params.allowedBranchId,
                  },
                  ...(otherVendorIds.length > 0
                    ? [{ vendorId: { in: otherVendorIds } }]
                    : []),
                ],
              },
            },
          },
          NOT: {
            order: { customer: { userId: params.userId } },
          },
        },
      };
    }

    if (!where) {
      return [];
    }

    const matching =
      typeof participantRepo.findMany === 'function'
        ? await participantRepo.findMany({
            where,
            select: { conversationId: true },
          })
        : [];

    await participantRepo.deleteMany({ where });
    return matching.map((row) => row.conversationId);
  }

  private emitConversationEvictions(userId: string, conversationIds: string[]) {
    if (!this.eventEmitter || conversationIds.length === 0) return;
    for (const conversationId of conversationIds) {
      this.eventEmitter.emit(
        EVENTS.CHAT_CONVERSATION_CLOSED,
        new ChatConversationClosedEvent(conversationId, [userId], 'system'),
      );
    }
  }

  // ─── Update a member's role ───────────────────────────────────────────────

  async updateRole(
    vendorId: string,
    memberId: string,
    dto: UpdateVendorMemberRoleDto,
    actorVendorRole?: VendorMemberRole,
    actorPlatformRole?: Role,
  ) {
    this.assertActorCanManageRoles(actorVendorRole, [dto.role]);

    const { updated, prunedConversationIds, targetUserId } =
      await this.prisma.$transaction(async (tx) => {
        // Lock vendor to prevent concurrent modifications
        await tx.$executeRaw`SELECT 1 FROM vendors WHERE id = ${vendorId} FOR UPDATE`;

        const member = await tx.vendorMember.findFirst({
          where: { id: memberId, vendorId },
        });
        if (!member) throw new NotFoundException(VendorMemberErrors.NOT_FOUND);

        this.assertActorCanManageRoles(actorVendorRole, [
          member.role,
          dto.role,
        ]);

        if (dto.branchId) {
          const branch = await tx.vendorBranch.findFirst({
            where: { id: dto.branchId, vendorId },
            select: { id: true },
          });
          if (!branch)
            throw new BadRequestException(VendorMemberErrors.BRANCH_NOT_FOUND);
        }

        const titleUpdate = this.buildTitleUpdateData(dto);
        if (titleUpdate) {
          await tx.user.update({
            where: { id: member.userId },
            data: titleUpdate,
          });
        }

        const updatedRow = await tx.vendorMember.update({
          where: { id: memberId },
          data: {
            role: dto.role,
            branchId: dto.branchId !== undefined ? dto.branchId : undefined,
          },
          include: {
            user: {
              select: MEMBER_USER_SELECT,
            },
          },
        });

        if (
          member.role === VendorMemberRole.OWNER &&
          dto.role !== VendorMemberRole.OWNER &&
          actorPlatformRole !== Role.SUPER_ADMIN
        ) {
          const ownerCount = await tx.vendorMember.count({
            where: { vendorId, role: VendorMemberRole.OWNER },
          });

          if (ownerCount === 0) {
            throw new BadRequestException(VendorMemberErrors.OWNER_REQUIRED);
          }
        }

        const effectiveBranchId =
          dto.branchId !== undefined ? dto.branchId : member.branchId;
        const narrowedToBranch =
          dto.role !== VendorMemberRole.OWNER &&
          Boolean(effectiveBranchId) &&
          (member.role === VendorMemberRole.OWNER ||
            !member.branchId ||
            member.branchId !== effectiveBranchId);

        const prunedIds = narrowedToBranch
          ? await this.pruneMemberConversationAccess(tx, {
              vendorId,
              userId: member.userId,
              fullRemoval: false,
              allowedBranchId: effectiveBranchId,
            })
          : [];

        return {
          updated: updatedRow,
          prunedConversationIds: prunedIds,
          targetUserId: member.userId,
        };
      });

    this.emitConversationEvictions(targetUserId, prunedConversationIds);
    return updated;
  }

  // ─── Remove a member ──────────────────────────────────────────────────────

  async removeMember(
    vendorId: string,
    memberId: string,
    actorUserId: string,
    actorVendorRole?: VendorMemberRole,
    actorPlatformRole?: Role,
  ) {
    this.assertActorCanManageRoles(actorVendorRole, []);

    const { targetUserId, prunedConversationIds } =
      await this.prisma.$transaction(async (tx) => {
        // Lock vendor
        await tx.$executeRaw`SELECT 1 FROM vendors WHERE id = ${vendorId} FOR UPDATE`;

        const member = await tx.vendorMember.findFirst({
          where: { id: memberId, vendorId },
        });
        if (!member) throw new NotFoundException(VendorMemberErrors.NOT_FOUND);

        this.assertActorCanManageRoles(actorVendorRole, [member.role]);

        if (member.userId === actorUserId) {
          throw new ForbiddenException(VendorMemberErrors.CANNOT_REMOVE_SELF);
        }

        await tx.vendorMember.delete({ where: { id: memberId } });

        if (
          member.role === VendorMemberRole.OWNER &&
          actorPlatformRole !== Role.SUPER_ADMIN
        ) {
          const ownerCount = await tx.vendorMember.count({
            where: { vendorId, role: VendorMemberRole.OWNER },
          });

          if (ownerCount === 0) {
            throw new BadRequestException(VendorMemberErrors.OWNER_REQUIRED);
          }
        }

        const prunedIds = await this.pruneMemberConversationAccess(tx, {
          vendorId,
          userId: member.userId,
          fullRemoval: true,
        });

        this.logger.log(`Member ${memberId} removed from vendor ${vendorId}`);
        return {
          targetUserId: member.userId,
          prunedConversationIds: prunedIds,
        };
      });

    this.emitConversationEvictions(targetUserId, prunedConversationIds);
    return { message: CommonSuccess.RESOURCE_DELETED };
  }
}
