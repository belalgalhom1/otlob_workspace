import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import {
  NotificationType,
  PartnerRequest,
  PartnerRequestStatus,
  Role,
} from '@prisma/client';
import { PrismaService } from '../../../infrastructure/prisma/prisma.service';
import { NotificationsService } from '../../notifications/notifications.service';
import { PartnerRequestErrors } from '../../../common/constants/response.constants';
import type { JwtAccessPayload } from '../../../common/interfaces/jwt-payload.interface';
import {
  CreatePartnerRequestDto,
  QueryPartnerRequestsDto,
  UpdatePartnerRequestStatusDto,
} from './dto/partner-request.dto';

type PartnerRequestWithRelations = PartnerRequest & {
  applicant?: {
    id: string;
    name: string;
    avatar: string | null;
    phone: string | null;
    email: string | null;
  } | null;
  reviewedBy?: {
    id: string;
    name: string | null;
  } | null;
};

const PARTNER_REQUEST_INCLUDE = {
  applicant: {
    select: {
      id: true,
      name: true,
      avatar: true,
      phone: true,
      email: true,
    },
  },
  reviewedBy: {
    select: {
      id: true,
      name: true,
    },
  },
} as const;

@Injectable()
export class PartnerRequestsService {
  private readonly logger = new Logger(PartnerRequestsService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly notificationsService?: NotificationsService,
  ) {}

  private formatRow(row: PartnerRequestWithRelations) {
    return {
      id: row.id,
      userId: row.userId,
      businessName: row.businessName,
      firstName: row.firstName,
      lastName: row.lastName,
      businessType: row.businessType,
      verticalId: row.verticalId,
      branchesCount: row.branchesCount,
      roleInBusiness: row.roleInBusiness,
      hasTradeLicense: row.hasTradeLicense,
      email: row.email,
      mobileNumber: row.mobileNumber,
      storeLandline: row.storeLandline,
      whatsappUpdates: row.whatsappUpdates,
      notes: row.notes,
      status: row.status,
      adminNotes: row.adminNotes,
      reviewedById: row.reviewedById,
      reviewedAt: row.reviewedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      applicant: row.applicant
        ? {
            id: row.applicant.id,
            name:
              row.applicant.name || `${row.firstName} ${row.lastName}`.trim(),
            avatar: row.applicant.avatar ?? null,
            phone: row.applicant.phone ?? row.mobileNumber,
            email: row.applicant.email ?? row.email,
          }
        : null,
      reviewer: row.reviewedBy
        ? {
            id: row.reviewedBy.id,
            name: row.reviewedBy.name ?? null,
          }
        : null,
    };
  }

  async create(actor: JwtAccessPayload, dto: CreatePartnerRequestDto) {
    // Prevent spam: allow only 1 active PENDING partner request per user at a time.
    const existingPending = await this.prisma.partnerRequest.findFirst({
      where: {
        userId: actor.sub,
        status: PartnerRequestStatus.PENDING,
      },
      select: { id: true },
    });
    if (existingPending) {
      throw new BadRequestException(PartnerRequestErrors.ALREADY_PENDING);
    }

    const resolvedVerticalId = dto.verticalId?.trim() || null;
    let resolvedBusinessType = dto.businessType.trim();

    if (resolvedVerticalId) {
      const vertical = await this.prisma.vendorVertical.findUnique({
        where: { id: resolvedVerticalId },
        select: { id: true, name: true, nameAr: true },
      });
      if (!vertical) {
        throw new BadRequestException(PartnerRequestErrors.INVALID_VERTICAL);
      }
      if (!resolvedBusinessType) {
        resolvedBusinessType = vertical.nameAr || vertical.name;
      }
    }

    const businessName = dto.businessName.trim();
    const firstName = dto.firstName.trim();
    const lastName = dto.lastName.trim();
    const email = dto.email.trim();
    const mobileNumber = dto.mobileNumber.trim();
    const storeLandline = dto.storeLandline?.trim() || null;
    const whatsappUpdates = Boolean(dto.whatsappUpdates);
    const notes = dto.notes?.trim() || null;
    const branchesCount = Math.max(
      1,
      Math.min(100, Math.round(dto.branchesCount)),
    );

    const created = await this.prisma.partnerRequest.create({
      data: {
        userId: actor.sub,
        businessName,
        firstName,
        lastName,
        businessType: resolvedBusinessType,
        verticalId: resolvedVerticalId,
        branchesCount,
        roleInBusiness: dto.roleInBusiness,
        hasTradeLicense: Boolean(dto.hasTradeLicense),
        email,
        mobileNumber,
        storeLandline,
        whatsappUpdates,
        notes,
        status: PartnerRequestStatus.PENDING,
      },
      include: PARTNER_REQUEST_INCLUDE,
    });

    this.logger.log(
      `New partner request ${created.id} submitted by user ${actor.sub} for "${businessName}" (${mobileNumber})`,
    );

    // Notify all active SUPER_ADMIN users immediately (DB + Socket + FCM Push).
    if (this.notificationsService) {
      try {
        const superAdmins = await this.prisma.user.findMany({
          where: {
            role: Role.SUPER_ADMIN,
            deletedAt: null,
            isBanned: false,
          },
          select: { id: true },
        });
        const applicantFullName = `${firstName} ${lastName}`.trim();

        await Promise.all(
          superAdmins.map((admin) =>
            this.notificationsService!
              .create({
                userId: admin.id,
                title: 'New Partner Registration Request',
                titleAr: 'طلب انضمام شريك جديد',
                body: `"${businessName}" (${resolvedBusinessType}) — ${applicantFullName} • ${mobileNumber}`,
                bodyAr: `طلب انضمام "${businessName}" (${resolvedBusinessType}) من ${applicantFullName} • ${mobileNumber}`,
                type: NotificationType.SYSTEM,
                collapseKey: `partner_request_${created.id}`,
                tag: `partner_request_${created.id}`,
                data: {
                  kind: 'partner_request',
                  route: 'partner_requests',
                  requestId: created.id,
                  applicantUserId: actor.sub,
                  applicantName: applicantFullName,
                  businessName,
                  businessType: resolvedBusinessType,
                  branchesCount: String(branchesCount),
                  roleInBusiness: dto.roleInBusiness,
                  hasTradeLicense: String(Boolean(dto.hasTradeLicense)),
                  email,
                  mobileNumber,
                  ...(storeLandline ? { storeLandline } : {}),
                  whatsappUpdates: String(whatsappUpdates),
                  ...(notes ? { notes } : {}),
                },
              })
              .catch((err: unknown) =>
                this.logger.error(
                  `Failed to notify super admin ${admin.id} about partner request ${created.id}: ${err instanceof Error ? err.message : String(err)}`,
                ),
              ),
          ),
        );
      } catch (err) {
        this.logger.error(
          `Failed to load super admins for partner request ${created.id}: ${err instanceof Error ? err.message : String(err)}`,
        );
      }
    }

    return this.formatRow(created);
  }

  async listMine(actor: JwtAccessPayload) {
    const rows = await this.prisma.partnerRequest.findMany({
      where: { userId: actor.sub },
      orderBy: { createdAt: 'desc' },
      take: 20,
      include: PARTNER_REQUEST_INCLUDE,
    });
    return rows.map((r) => this.formatRow(r));
  }

  async findAll(query: QueryPartnerRequestsDto) {
    const page = Math.max(1, Number(query.page ?? 1));
    const limit = Math.max(1, Math.min(100, Number(query.limit ?? 20)));
    const skip = (page - 1) * limit;
    const where = query.status ? { status: query.status } : {};

    const [rows, total, pendingCount] = await Promise.all([
      this.prisma.partnerRequest.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take: limit,
        skip,
        include: PARTNER_REQUEST_INCLUDE,
      }),
      this.prisma.partnerRequest.count({ where }),
      this.prisma.partnerRequest.count({
        where: { status: PartnerRequestStatus.PENDING },
      }),
    ]);

    return {
      items: rows.map((r) => this.formatRow(r)),
      total,
      pendingCount,
      page,
      limit,
      totalPages: Math.max(1, Math.ceil(total / limit)),
    };
  }

  async findOne(id: string) {
    const row = await this.prisma.partnerRequest.findUnique({
      where: { id },
      include: PARTNER_REQUEST_INCLUDE,
    });
    if (!row) {
      throw new NotFoundException(PartnerRequestErrors.NOT_FOUND);
    }
    return this.formatRow(row);
  }

  async updateStatus(
    actor: JwtAccessPayload,
    id: string,
    dto: UpdatePartnerRequestStatusDto,
  ) {
    const existing = await this.findOne(id);
    const adminNotes = dto.adminNotes?.trim();

    const updated = await this.prisma.partnerRequest.update({
      where: { id },
      data: {
        status: dto.status,
        ...(adminNotes ? { adminNotes } : {}),
        reviewedById: actor.sub,
        reviewedAt: new Date(),
      },
      include: PARTNER_REQUEST_INCLUDE,
    });

    // Notify applicant on meaningful status decisions.
    if (
      this.notificationsService &&
      (dto.status === PartnerRequestStatus.APPROVED ||
        dto.status === PartnerRequestStatus.REJECTED ||
        dto.status === PartnerRequestStatus.CONTACTED)
    ) {
      const copy =
        dto.status === PartnerRequestStatus.APPROVED
          ? {
              title: 'Partner Application Approved!',
              titleAr: 'تمت الموافقة على طلب الشراكة!',
              body: `Great news! Your partner application for "${existing.businessName}" has been approved. Our team will finalize onboarding with you.`,
              bodyAr: `خبر سار! تمت الموافقة على طلب انضمام "${existing.businessName}" كشريك في أطلب. سيتواصل معك فريقنا لاستكمال التفعيل.`,
            }
          : dto.status === PartnerRequestStatus.CONTACTED
            ? {
                title: 'Partner Application Under Follow-up',
                titleAr: 'جاري متابعة طلب الشراكة',
                body: `Our onboarding team is following up on your partner request for "${existing.businessName}".`,
                bodyAr: `فريق أطلب يقوم بمتابعة طلب انضمام "${existing.businessName}" وسيتواصل معك قريباً.`,
              }
            : {
                title: 'Partner Application Update',
                titleAr: 'تحديث بخصوص طلب الشراكة',
                body: `Your partner application for "${existing.businessName}" was not approved at this time.${adminNotes ? ` Note: ${adminNotes}` : ''}`,
                bodyAr: `نعتذر، لم يتم قبول طلب انضمام "${existing.businessName}" في الوقت الحالي.${adminNotes ? ` ملاحظة: ${adminNotes}` : ''}`,
              };

      await this.notificationsService
        .create({
          userId: existing.userId,
          title: copy.title,
          titleAr: copy.titleAr,
          body: copy.body,
          bodyAr: copy.bodyAr,
          type: NotificationType.SYSTEM,
          collapseKey: `partner_request_status_${id}_${dto.status}`,
          tag: `partner_request_status_${id}`,
          data: {
            kind: 'partner_request_status',
            requestId: id,
            status: dto.status,
            businessName: existing.businessName,
          },
        })
        .catch(() => {});
    }

    return this.formatRow(updated);
  }
}
