import { Injectable, Logger, Optional } from '@nestjs/common';
import { OnEvent } from '@nestjs/event-emitter';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { NotificationType, Permission, Role } from '@prisma/client';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import {
  EVENT_JOBS,
  QUEUES,
} from '../../infrastructure/queue/queues.constants';
import { EVENTS } from '../events/event-names';
import {
  DriverManagerPayoutCompletedEvent,
  DriverWalletAdjustedEvent,
  VendorWalletAdjustedEvent,
  WalletTopUpReviewedEvent,
  WalletTopUpSubmittedEvent,
} from '../events/wallet.events';

function formatWalletLabel(
  type: string | null | undefined,
  number: string | null | undefined,
  lang: 'en' | 'ar',
): string {
  const normalizedType = (type ?? '').trim().toUpperCase();
  const typeLabel = !normalizedType
    ? ''
    : normalizedType.includes('INSTAPAY')
      ? lang === 'ar'
        ? 'إنستا باي'
        : 'InstaPay'
      : lang === 'ar'
        ? 'محفظة إلكترونية'
        : 'Mobile Wallet';
  const cleanNumber = (number ?? '').trim();
  if (typeLabel && cleanNumber) return `${typeLabel} - ${cleanNumber}`;
  return typeLabel || cleanNumber;
}

/**
 * Owns push/in-app/socket notifications for driver wallet top-up / adjustment
 * submissions and Super Admin / Finance Admin approval & rejection reviews.
 */
@Injectable()
export class WalletListener {
  private readonly logger = new Logger(WalletListener.name);

  constructor(
    @InjectQueue(QUEUES.EVENTS) private readonly eventsQueue: Queue,
    @Optional() private readonly prisma?: PrismaService,
  ) {}

  private enqueueNotification(
    dto: {
      userId: string;
      title: string;
      titleAr?: string | null;
      body?: string | null;
      bodyAr?: string | null;
      type: NotificationType;
      dedupeKey?: string;
      collapseKey?: string;
      tag?: string;
      data?: Record<string, unknown>;
    },
    jobId: string,
    context: string,
    includeStack = false,
  ) {
    return this.eventsQueue
      .add(EVENT_JOBS.NOTIFY, { dto }, { jobId })
      .catch((error: unknown) => {
        this.logger.error(
          `Failed to enqueue ${context}: ${error instanceof Error ? error.message : String(error)}`,
          includeStack && error instanceof Error ? error.stack : undefined,
        );
      });
  }

  @OnEvent(EVENTS.WALLET_TOPUP_SUBMITTED, { async: true })
  async handleTopUpSubmitted(event: WalletTopUpSubmittedEvent) {
    if (!this.prisma) {
      this.logger.warn(
        `PrismaService unavailable; cannot resolve Super Admin recipients for top-up ${event.requestId}`,
      );
      return;
    }

    try {
      const recipients = await this.prisma.user.findMany({
        where: {
          isBanned: false,
          deletedAt: null,
          id: { not: event.driverUserId },
          OR: [
            { role: Role.SUPER_ADMIN },
            {
              role: Role.ADMIN,
              permissions: { has: Permission.MANAGE_FINANCE },
            },
          ],
        },
        select: { id: true },
      });

      const uniqueRecipientIds = Array.from(
        new Set(recipients.map((r) => r.id).filter(Boolean)),
      );

      if (uniqueRecipientIds.length === 0) {
        this.logger.warn(
          `No eligible Super Admin / MANAGE_FINANCE admin recipients found for driver adjustment ${event.requestId}`,
        );
        return;
      }

      const driverName = event.driverName.trim() || 'Driver';
      const walletEn = formatWalletLabel(
        event.platformWalletType,
        event.platformWalletNumber,
        'en',
      );
      const walletAr = formatWalletLabel(
        event.platformWalletType,
        event.platformWalletNumber,
        'ar',
      );
      const walletSuffixEn = walletEn ? ` (${walletEn})` : '';
      const walletSuffixAr = walletAr ? ` (${walletAr})` : '';

      this.logger.log(
        `Enqueuing driver adjustment ${event.requestId} notification for ${uniqueRecipientIds.length} eligible admin(s)`,
      );

      await Promise.all(
        uniqueRecipientIds.map((adminId) => {
          const dedupeKey = `wallet_topup_submitted:${event.requestId}:${adminId}`;
          const jobId = `wallet_topup_submitted_${event.requestId}_${adminId}`;
          return this.enqueueNotification(
            {
              userId: adminId,
              title: 'New Driver Adjustment Request',
              titleAr: 'طلب تسوية محفظة جديد من سائق',
              body: `${driverName} submitted a wallet adjustment of ${event.amount} EGP${walletSuffixEn}.`,
              bodyAr: `قدّم السائق ${driverName} طلب تسوية محفظة بمبلغ ${event.amount} ج.م${walletSuffixAr}.`,
              type: NotificationType.PAYMENT,
              dedupeKey,
              collapseKey: `wallet_topup_${event.requestId}`,
              tag: `wallet_topup_${event.requestId}`,
              data: {
                kind: 'wallet_topup',
                action: 'submitted',
                route: 'wallet_topup_details',
                requestId: event.requestId,
                topUpId: event.requestId,
                driverId: event.driverId,
                driverName,
                amount: String(event.amount),
                status: 'PENDING',
                platformWalletType: event.platformWalletType,
                platformWalletNumber: event.platformWalletNumber,
              },
            },
            jobId,
            `driver adjustment notification for admin ${adminId}`,
          );
        }),
      );
    } catch (error: unknown) {
      this.logger.error(
        `Failed to notify Super Admins for driver adjustment ${event.requestId}: ${error instanceof Error ? error.message : String(error)}`,
        error instanceof Error ? error.stack : undefined,
      );
    }
  }

  @OnEvent(EVENTS.WALLET_TOPUP_REVIEWED, { async: true })
  async handleTopUpReviewed(event: WalletTopUpReviewedEvent) {
    if (!event.driverUserId) {
      this.logger.warn(
        `Missing driverUserId for reviewed adjustment ${event.requestId}; skipping driver notification`,
      );
      return;
    }

    const isApproved = event.status === 'APPROVED';
    const trimmedNotes = event.notes?.trim() || null;
    const walletEn = formatWalletLabel(
      event.platformWalletType,
      event.platformWalletNumber,
      'en',
    );
    const walletAr = formatWalletLabel(
      event.platformWalletType,
      event.platformWalletNumber,
      'ar',
    );
    const walletSuffixEn = walletEn ? ` (${walletEn})` : '';
    const walletSuffixAr = walletAr ? ` (${walletAr})` : '';

    let title: string;
    let titleAr: string;
    let body: string;
    let bodyAr: string;

    if (isApproved) {
      title = 'Wallet Adjustment Approved';
      titleAr = 'تمت الموافقة على تسوية المحفظة';
      const balanceEn =
        event.newBalance !== null
          ? ` New balance: ${event.newBalance} EGP.`
          : '';
      const balanceAr =
        event.newBalance !== null
          ? ` الرصيد الحالي: ${event.newBalance} ج.م.`
          : '';
      const unsuspendedEn = event.unsuspended
        ? ' Your account is now active and you can receive orders again.'
        : '';
      const unsuspendedAr = event.unsuspended
        ? ' تم فك تعليق حسابك ويمكنك الآن استقبال الطلبات مرة أخرى.'
        : '';
      const notesEn = trimmedNotes ? ` Note: ${trimmedNotes}` : '';
      const notesAr = trimmedNotes ? ` ملاحظة: ${trimmedNotes}` : '';
      body = `Your adjustment request of ${event.amount} EGP${walletSuffixEn} was approved.${balanceEn}${unsuspendedEn}${notesEn}`;
      bodyAr = `تمت الموافقة على طلب تسوية المحفظة بمبلغ ${event.amount} ج.م${walletSuffixAr}.${balanceAr}${unsuspendedAr}${notesAr}`;
    } else {
      title = 'Wallet Adjustment Rejected';
      titleAr = 'تم رفض تسوية المحفظة';
      const reasonEn = trimmedNotes ? ` Reason: ${trimmedNotes}` : '';
      const reasonAr = trimmedNotes ? ` السبب: ${trimmedNotes}` : '';
      body = `Your adjustment request of ${event.amount} EGP${walletSuffixEn} was rejected.${reasonEn}`;
      bodyAr = `تم رفض طلب تسوية المحفظة بمبلغ ${event.amount} ج.م${walletSuffixAr}.${reasonAr}`;
    }

    const dedupeKey = `wallet_topup_reviewed:${event.requestId}:${event.status}:${event.driverUserId}`;
    const jobId = `wallet_topup_reviewed_${event.requestId}_${event.status}_${event.driverUserId}`;

    await this.enqueueNotification(
      {
        userId: event.driverUserId,
        title,
        titleAr,
        body,
        bodyAr,
        type: NotificationType.PAYMENT,
        dedupeKey,
        collapseKey: `wallet_topup_${event.requestId}`,
        tag: `wallet_topup_${event.requestId}`,
        data: {
          kind: 'wallet_topup',
          action: isApproved ? 'approved' : 'rejected',
          route: '/wallet',
          requestId: event.requestId,
          topUpId: event.requestId,
          driverId: event.driverId,
          amount: String(event.amount),
          status: event.status,
          ...(trimmedNotes ? { notes: trimmedNotes } : {}),
          ...(event.newBalance !== null
            ? { newBalance: String(event.newBalance) }
            : {}),
          ...(event.unsuspended ? { unsuspended: 'true' } : {}),
        },
      },
      jobId,
      `driver adjustment review notification for request ${event.requestId}`,
      true,
    );

    this.logger.log(
      `Enqueued driver adjustment ${event.status} notification for driver user ${event.driverUserId} (request ${event.requestId})`,
    );
  }

  @OnEvent(EVENTS.DRIVER_MANAGER_PAYOUT_COMPLETED, { async: true })
  async handleDriverManagerPayoutCompleted(
    event: DriverManagerPayoutCompletedEvent,
  ) {
    if (!event.managerUserId) {
      this.logger.warn(
        `Missing managerUserId for payout ${event.transactionId}; skipping notification`,
      );
      return;
    }

    const trimmedNotes = (event.notes ?? '').trim();
    const hasReceipt = Boolean((event.receiptUrl ?? '').trim());
    const receiptEn = hasReceipt ? ' A transfer receipt is attached.' : '';
    const receiptAr = hasReceipt ? ' تم إرفاق إيصال التحويل.' : '';
    const notesEn = trimmedNotes ? ` Note: ${trimmedNotes}` : '';
    const notesAr = trimmedNotes ? ` ملاحظة: ${trimmedNotes}` : '';

    const title = 'Wallet Payout Transferred';
    const titleAr = 'تم تحويل مستحقات محفظتك';
    const body = `A payout of ${event.amount} EGP has been transferred to you. Current balance: ${event.newBalance} EGP.${receiptEn}${notesEn}`;
    const bodyAr = `تم تحويل مبلغ ${event.amount} ج.م من محفظتك. الرصيد الحالي: ${event.newBalance} ج.م.${receiptAr}${notesAr}`;

    const dedupeKey = `driver_manager_payout:${event.transactionId}:${event.managerUserId}`;
    const jobId = `driver_manager_payout_${event.transactionId}_${event.managerUserId}`;

    await this.enqueueNotification(
      {
        userId: event.managerUserId,
        title,
        titleAr,
        body,
        bodyAr,
        type: NotificationType.PAYMENT,
        dedupeKey,
        collapseKey: `driver_manager_payout_${event.transactionId}`,
        tag: `driver_manager_payout_${event.transactionId}`,
        data: {
          kind: 'driver_manager_payout',
          action: 'payout',
          route: 'driver_manager_wallet',
          transactionId: event.transactionId,
          managerId: event.managerId,
          amount: String(event.amount),
          newBalance: String(event.newBalance),
          ...(hasReceipt ? { receiptUrl: event.receiptUrl!.trim() } : {}),
          ...(trimmedNotes ? { notes: trimmedNotes } : {}),
        },
      },
      jobId,
      `driver manager payout notification for tx ${event.transactionId}`,
      true,
    );

    this.logger.log(
      `Enqueued driver manager payout notification for user ${event.managerUserId} (tx ${event.transactionId})`,
    );
  }

  private buildManualAdjustmentCopy(params: {
    target: 'driver' | 'vendor';
    transactionType: string;
    amount: number;
    newBalance: number;
    note?: string | null;
    storeName?: string | null;
    storeNameAr?: string | null;
  }) {
    const type = (params.transactionType || 'ADJUSTMENT').trim().toUpperCase();
    const absAmount = Math.abs(params.amount);
    const isDebit = params.amount < 0;
    const trimmedNote = (params.note ?? '').trim();
    const noteEn = trimmedNote ? ` Note: ${trimmedNote}` : '';
    const noteAr = trimmedNote ? ` ملاحظة: ${trimmedNote}` : '';
    const storeNameEn = (params.storeName ?? '').trim();
    const storeNameAr = (params.storeNameAr ?? storeNameEn).trim();
    const storeEn = storeNameEn ? ` (${storeNameEn})` : '';
    const storeAr = storeNameAr ? ` (${storeNameAr})` : '';

    if (params.target === 'driver') {
      if (type === 'PENALTY') {
        return {
          title: 'Wallet Penalty Applied',
          titleAr: 'تم خصم غرامة من المحفظة',
          body: `${absAmount} EGP has been deducted from your wallet. Current balance: ${params.newBalance} EGP.${noteEn}`,
          bodyAr: `تم خصم ${absAmount} ج.م من محفظتك. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
        };
      }
      if (type === 'PAYOUT') {
        return isDebit
          ? {
              title: 'Wallet Payout Transferred',
              titleAr: 'تم تحويل مستحقات محفظتك',
              body: `A payout of ${absAmount} EGP has been transferred from your wallet. Current balance: ${params.newBalance} EGP.${noteEn}`,
              bodyAr: `تم تحويل مبلغ ${absAmount} ج.م من محفظتك. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
            }
          : {
              title: 'Wallet Payout Credited',
              titleAr: 'تم إضافة مستحقات لمحفظتك',
              body: `A payout of ${absAmount} EGP has been credited to your wallet. Current balance: ${params.newBalance} EGP.${noteEn}`,
              bodyAr: `تم إضافة مبلغ ${absAmount} ج.م إلى محفظتك. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
            };
      }
      if (type === 'BONUS') {
        return {
          title: 'Bonus Credited!',
          titleAr: 'تم إضافة مكافأة!',
          body: `You received a ${absAmount} EGP bonus in your wallet. Current balance: ${params.newBalance} EGP.${noteEn}`,
          bodyAr: `حصلت على مكافأة بقيمة ${absAmount} ج.م في محفظتك. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
        };
      }
      return isDebit
        ? {
            title: 'Wallet Deduction',
            titleAr: 'خصم من المحفظة',
            body: `${absAmount} EGP has been deducted from your wallet. Current balance: ${params.newBalance} EGP.${noteEn}`,
            bodyAr: `تم خصم ${absAmount} ج.م من محفظتك. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
          }
        : {
            title: 'Wallet Credited',
            titleAr: 'تم شحن المحفظة',
            body: `${absAmount} EGP has been added to your wallet. Current balance: ${params.newBalance} EGP.${noteEn}`,
            bodyAr: `تم إضافة ${absAmount} ج.م إلى محفظتك. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
          };
    }

    if (type === 'PAYOUT') {
      return isDebit
        ? {
            title: 'Store Wallet Payout Transferred',
            titleAr: 'تم تحويل مستحقات المتجر',
            body: `A payout of ${absAmount} EGP has been transferred${storeEn}. Current balance: ${params.newBalance} EGP.${noteEn}`,
            bodyAr: `تم تحويل مبلغ ${absAmount} ج.م من محفظة المتجر${storeAr}. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
          }
        : {
            title: 'Store Wallet Payout Credited',
            titleAr: 'تم إضافة مستحقات لمتجرك',
            body: `A payout of ${absAmount} EGP has been credited${storeEn}. Current balance: ${params.newBalance} EGP.${noteEn}`,
            bodyAr: `تم إضافة مبلغ ${absAmount} ج.م إلى محفظة المتجر${storeAr}. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
          };
    }
    if (type === 'REFUND') {
      return isDebit
        ? {
            title: 'Store Refund Deduction',
            titleAr: 'خصم استرداد من محفظة المتجر',
            body: `A refund adjustment of ${absAmount} EGP has been deducted${storeEn}. Current balance: ${params.newBalance} EGP.${noteEn}`,
            bodyAr: `تم خصم تسوية استرداد بقيمة ${absAmount} ج.م من محفظة المتجر${storeAr}. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
          }
        : {
            title: 'Store Refund Credited',
            titleAr: 'تم إضافة استرداد لمحفظة المتجر',
            body: `A refund of ${absAmount} EGP has been credited${storeEn}. Current balance: ${params.newBalance} EGP.${noteEn}`,
            bodyAr: `تم إضافة استرداد بقيمة ${absAmount} ج.م إلى محفظة المتجر${storeAr}. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
          };
    }
    return isDebit
      ? {
          title: 'Store Wallet Deduction',
          titleAr: 'خصم من محفظة المتجر',
          body: `${absAmount} EGP has been deducted from the store wallet${storeEn}. Current balance: ${params.newBalance} EGP.${noteEn}`,
          bodyAr: `تم خصم ${absAmount} ج.م من محفظة المتجر${storeAr}. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
        }
      : {
          title: 'Store Wallet Credited',
          titleAr: 'تم شحن محفظة المتجر',
          body: `${absAmount} EGP has been added to the store wallet${storeEn}. Current balance: ${params.newBalance} EGP.${noteEn}`,
          bodyAr: `تم إضافة ${absAmount} ج.م إلى محفظة المتجر${storeAr}. الرصيد الحالي: ${params.newBalance} ج.م.${noteAr}`,
        };
  }

  @OnEvent(EVENTS.DRIVER_WALLET_ADJUSTED, { async: true })
  async handleDriverWalletAdjusted(event: DriverWalletAdjustedEvent) {
    if (!event.driverUserId) {
      this.logger.warn(
        `Missing driverUserId for tx ${event.transactionId}; skipping notification`,
      );
      return;
    }

    const normalizedType = (event.transactionType || 'ADJUSTMENT')
      .trim()
      .toUpperCase();
    const trimmedNote = (event.note ?? '').trim();
    const copy = this.buildManualAdjustmentCopy({
      target: 'driver',
      transactionType: normalizedType,
      amount: event.amount,
      newBalance: event.newBalance,
      note: trimmedNote,
    });

    const dedupeKey = `driver_wallet_adjusted:${event.transactionId}:${event.driverUserId}`;
    const jobId = `driver_wallet_adjusted_${event.transactionId}_${event.driverUserId}`;

    await this.enqueueNotification(
      {
        userId: event.driverUserId,
        ...copy,
        type: NotificationType.PAYMENT,
        dedupeKey,
        collapseKey: `driver_wallet_${event.transactionId}`,
        tag: `driver_wallet_${event.transactionId}`,
        data: {
          kind: 'driver_wallet',
          route: '/wallet',
          transactionId: event.transactionId,
          transactionType: normalizedType,
          amount: String(event.amount),
          newBalance: String(event.newBalance),
          ...(trimmedNote ? { note: trimmedNote } : {}),
        },
      },
      jobId,
      `driver wallet adjustment notification for tx ${event.transactionId}`,
      true,
    );
  }

  @OnEvent(EVENTS.VENDOR_WALLET_ADJUSTED, { async: true })
  async handleVendorWalletAdjusted(event: VendorWalletAdjustedEvent) {
    if (!this.prisma?.vendorMember?.findMany) {
      this.logger.warn(
        `Prisma vendorMember unavailable when notifying for vendor wallet tx ${event.transactionId}`,
      );
      return;
    }

    const members = await this.prisma.vendorMember.findMany({
      where: {
        vendorId: event.vendorId,
        user: {
          isBanned: false,
          deletedAt: null,
        },
      },
      select: {
        userId: true,
        vendor: {
          select: {
            storeName: true,
            storeNameAr: true,
          },
        },
      },
    });

    const recipientIds = Array.from(
      new Set(members.map((m) => m.userId).filter(Boolean)),
    );
    if (recipientIds.length === 0) {
      this.logger.debug(
        `No active vendor member recipients found for vendor ${event.vendorId} tx ${event.transactionId}`,
      );
      return;
    }

    const firstVendor = (
      members[0] as {
        vendor?: { storeName?: string | null; storeNameAr?: string | null } | null;
      }
    )?.vendor;
    const normalizedType = (event.transactionType || 'ADJUSTMENT')
      .trim()
      .toUpperCase();
    const trimmedNote = (event.note ?? '').trim();
    const copy = this.buildManualAdjustmentCopy({
      target: 'vendor',
      transactionType: normalizedType,
      amount: event.amount,
      newBalance: event.newBalance,
      note: trimmedNote,
      storeName: firstVendor?.storeName ?? null,
      storeNameAr: firstVendor?.storeNameAr ?? null,
    });

    await Promise.all(
      recipientIds.map((userId) =>
        this.enqueueNotification(
          {
            userId,
            ...copy,
            type: NotificationType.PAYMENT,
            dedupeKey: `vendor_wallet_adjusted:${event.transactionId}:${userId}`,
            collapseKey: `vendor_wallet_${event.transactionId}`,
            tag: `vendor_wallet_${event.transactionId}`,
            data: {
              kind: 'vendor_wallet',
              route: 'vendor_wallet',
              transactionId: event.transactionId,
              vendorId: event.vendorId,
              transactionType: normalizedType,
              amount: String(event.amount),
              newBalance: String(event.newBalance),
              ...(trimmedNote ? { note: trimmedNote } : {}),
            },
          },
          `vendor_wallet_adjusted_${event.transactionId}_${userId}`,
          `vendor wallet adjustment notification for tx ${event.transactionId}`,
          true,
        ),
      ),
    );
  }
}
