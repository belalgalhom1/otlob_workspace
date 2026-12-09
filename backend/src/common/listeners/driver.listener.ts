import { Injectable, Logger, Optional } from '@nestjs/common';
import { OnEvent } from '@nestjs/event-emitter';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import {
  DriverRankChangeReason,
  DriverStatus,
  DriverTier,
  NotificationType,
  Role,
} from '@prisma/client';
import { SocketService } from '../../infrastructure/socket/socket.service';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import {
  DriverApprovedEvent,
  DriverBreakDecidedEvent,
  DriverBreakDecision,
  DriverRankEvaluationFailedEvent,
  DriverRankUpdatedEvent,
  DriverStatusChangedEvent,
} from '../events';
import { EVENTS } from '../events/event-names';
import { WS_EVENTS } from '../events/ws-events';
import {
  EVENT_JOBS,
  QUEUES,
} from '../../infrastructure/queue/queues.constants';
import { DriverTrackingService } from '../../features/location/driver-tracking.service';

/**
 * Owns driver lifecycle notifications & socket effects: account status
 * transitions, break decisions, and weekly ranking updates/failures.
 */
@Injectable()
export class DriverListener {
  private readonly logger = new Logger(DriverListener.name);

  constructor(
    private readonly socketService: SocketService,
    @InjectQueue(QUEUES.EVENTS) private readonly eventsQueue: Queue,
    @Optional() private readonly prisma?: PrismaService,
    @Optional() private readonly driverTracking?: DriverTrackingService,
  ) {}

  private async enqueueNotification(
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
    context: string,
  ) {
    try {
      await this.eventsQueue.add(EVENT_JOBS.NOTIFY, { dto });
    } catch (error: unknown) {
      this.logger.error(
        `Failed to enqueue ${context}: ${error instanceof Error ? error.message : String(error)}`,
      );
    }
  }

  @OnEvent(EVENTS.DRIVER_STATUS_CHANGED, { async: true })
  async handleStatusChanged(event: DriverStatusChangedEvent) {
    this.logger.debug(
      `Driver ${event.driverId}: ${event.oldStatus} → ${event.newStatus}`,
    );

    if (
      this.driverTracking &&
      (event.newStatus === DriverStatus.OFFLINE ||
        event.newStatus === DriverStatus.ON_BREAK ||
        event.newStatus === DriverStatus.SUSPENDED)
    ) {
      await this.driverTracking
        .evictDriverPresence(event.driverId, event.driverUserId)
        .catch((err: unknown) =>
          this.logger.warn(
            `Failed to evict geo presence for driver ${event.driverId}: ${err instanceof Error ? err.message : String(err)}`,
          ),
        );
    }

    if (event.newStatus === DriverStatus.SUSPENDED && event.driverUserId) {
      Promise.resolve(
        this.socketService.disconnectUser(event.driverUserId),
      ).catch((err: unknown) =>
        this.logger.error(
          `Failed to disconnect suspended driver socket: ${err instanceof Error ? err.message : String(err)}`,
        ),
      );
    }

    if (!event.driverUserId) return;

    if (
      event.newStatus !== DriverStatus.SUSPENDED &&
      typeof this.socketService?.emitToUser === 'function'
    ) {
      Promise.resolve(
        this.socketService.emitToUser(
          event.driverUserId,
          WS_EVENTS.DRIVER_STATUS_CHANGED,
          {
            driverId: event.driverId,
            oldStatus: event.oldStatus,
            newStatus: event.newStatus,
            reason: event.reason ?? null,
          },
        ),
      ).catch((err: unknown) =>
        this.logger.error(
          `Failed to emit ${WS_EVENTS.DRIVER_STATUS_CHANGED}: ${err instanceof Error ? err.message : String(err)}`,
        ),
      );
    }

    let dto:
      | {
          userId: string;
          title: string;
          titleAr: string;
          body: string;
          bodyAr: string;
          type: NotificationType;
          dedupeKey?: string;
          collapseKey?: string;
          tag?: string;
          data: Record<string, unknown>;
        }
      | undefined;

    const bucket = Math.floor(Date.now() / 10_000);
    if (
      event.reason === 'UNPAID_COMMISSION' &&
      event.newStatus === DriverStatus.SUSPENDED
    ) {
      dto = {
        userId: event.driverUserId,
        title: 'Account Suspended',
        titleAr: 'تم تعليق الحساب',
        body: 'You have been suspended for unpaid commissions. Please settle your wallet to receive orders again.',
        bodyAr:
          'تم تعليق حسابك بسبب العمولات غير المدفوعة. يرجى تسوية محفظتك لاستقبال الطلبات مرة أخرى.',
        type: NotificationType.SYSTEM,
        dedupeKey: `driver_status:${event.driverId}:SUSPENDED:UNPAID_COMMISSION:${bucket}`,
        collapseKey: `driver_status_${event.driverId}`,
        tag: `driver_status_${event.driverId}`,
        data: {
          kind: 'driver_status',
          type: 'DRIVER_STATUS_CHANGED',
          reason: 'UNPAID_COMMISSION',
        },
      };
    } else if (event.reason === 'SETTLEMENT_REQUIRED') {
      dto = {
        userId: event.driverUserId,
        title: 'Settlement Required',
        titleAr: 'مطلوب تسوية',
        body: 'You have reached the settlement milestone. Please transfer the money you owe to the platform wallet to keep receiving new orders.',
        bodyAr:
          'وصلت إلى حد التسوية. يرجى تحويل المبلغ المستحق إلى محفظة المنصة لاستمرار استقبال طلبات جديدة.',
        type: NotificationType.SYSTEM,
        dedupeKey: `driver_status:${event.driverId}:SETTLEMENT_REQUIRED:${bucket}`,
        collapseKey: `driver_status_${event.driverId}`,
        tag: `driver_status_${event.driverId}`,
        data: {
          kind: 'driver_status',
          type: 'DRIVER_STATUS_CHANGED',
          reason: 'SETTLEMENT_REQUIRED',
        },
      };
    } else if (event.reason === 'UNPAID_COMMISSION_SETTLED') {
      // WalletListener.handleTopUpReviewed already sends the unified
      // approval + account-unsuspended notification with /wallet deep link;
      // skipping here prevents duplicate push notifications on approval.
      return;
    }

    if (!dto) return;

    await this.enqueueNotification(dto, 'driver status notification');
  }

  @OnEvent(EVENTS.DRIVER_BREAK_DECIDED, { async: true })
  async handleBreakDecided(event: DriverBreakDecidedEvent) {
    const copy: Record<
      DriverBreakDecision,
      { title: string; titleAr: string; body: string; bodyAr: string }
    > = {
      approved: {
        title: 'Break approved',
        titleAr: 'تمت الموافقة على الاستراحة',
        body: 'Your break was approved. You are now on break and will not receive orders.',
        bodyAr:
          'تمت الموافقة على استراحتك. أنت الآن في استراحة ولن تصلك طلبات.',
      },
      rejected: {
        title: 'Break request rejected',
        titleAr: 'تم رفض طلب الاستراحة',
        body: 'An admin rejected your break request. You are still online.',
        bodyAr: 'رفض المشرف طلب الاستراحة. ما زلت متاحًا.',
      },
      granted: {
        title: 'Break granted',
        titleAr: 'تم منح استراحة',
        body: 'An admin gave you a break. You are now on break.',
        bodyAr: 'منحك المشرف استراحة. أنت الآن في استراحة.',
      },
      ended_by_admin: {
        title: 'Break ended by admin',
        titleAr: 'أنهى المشرف الاستراحة',
        body: 'An admin ended your break early. Your break is over.',
        bodyAr: 'أنهى المشرف استراحتك مبكرًا. انتهت الاستراحة.',
      },
      auto_ended: {
        title: 'Break auto-ended',
        titleAr: 'انتهت الاستراحة تلقائيًا',
        body: 'Your break reached the maximum length and was ended.',
        bodyAr: 'بلغت استراحتك الحد الأقصى وتم إنهاؤها.',
      },
      request_expired: {
        title: 'Break request expired',
        titleAr: 'انتهت صلاحية طلب الاستراحة',
        body: 'Your break request expired without admin approval. You can request again.',
        bodyAr: 'انتهت صلاحية طلب الاستراحة دون موافقة. يمكنك الطلب مرة أخرى.',
      },
    };

    const text = copy[event.action];
    if (!text) return;

    await this.enqueueNotification(
      {
        userId: event.driverUserId,
        title: text.title,
        titleAr: text.titleAr,
        body: text.body,
        bodyAr: text.bodyAr,
        type: NotificationType.SYSTEM,
        dedupeKey: `driver_break:${event.breakId}:${event.action}`,
        collapseKey: `break_${event.breakId}`,
        tag: `break_${event.breakId}`,
        data: {
          kind: 'break',
          type: `DRIVER_BREAK_${event.action.toUpperCase()}`,
          action: event.action,
          breakId: event.breakId,
          driverId: event.driverId,
        },
      },
      'break notification',
    );
  }

  @OnEvent(EVENTS.DRIVER_RANK_UPDATED, { async: true })
  async handleRankUpdated(event: DriverRankUpdatedEvent) {
    if (!event.driverUserId || event.previousTier === event.newTier) {
      return;
    }

    const newTier = event.newTier as DriverTier;
    const scoreText =
      event.performancePercentage != null
        ? `${Number(event.performancePercentage.toFixed(2))}%`
        : null;
    const periodSuffix = event.periodKey ? ` (${event.periodKey})` : '';
    const reasonSuffixEn = event.overrideReason
      ? ` Reason: ${event.overrideReason}`
      : '';
    const reasonSuffixAr = event.overrideReason
      ? ` السبب: ${event.overrideReason}`
      : '';

    let title: string;
    let titleAr: string;
    let body: string;
    let bodyAr: string;

    if (newTier === DriverTier.BRONZE) {
      title = "Alert: You're Now in the Bronze Tier";
      titleAr = 'تنبيه: أنت الآن في المستوى البرونزي';
      if (event.changeReason === DriverRankChangeReason.ADMIN_OVERRIDE) {
        body = `Be careful — an administrator moved your badge to the Bronze tier.${reasonSuffixEn} Stay consistent with your orders and shifts to move back up.`;
        bodyAr = `انتبه — قام المشرف بتعيين مستواك إلى البرونزي.${reasonSuffixAr} التزم بأدائك ومواعيد وردياتك للارتقاء مجدداً.`;
      } else {
        body = scoreText
          ? `Be careful — your weekly score was ${scoreText}${periodSuffix}, placing you in the Bronze tier. Improve your acceptance, completion, and shift punctuality to climb back to Silver or Gold.`
          : 'Be careful — your badge is now Bronze. Improve your acceptance, completion, and shift punctuality to climb back to Silver or Gold.';
        bodyAr = scoreText
          ? `انتبه — نسبة أدائك الأسبوعية ${scoreText}${periodSuffix} مما وضعك في المستوى البرونزي. حافظ على قبول الطلبات وإتمامها والالتزام بمواعيد الورديات للعودة إلى الفضي أو الذهبي.`
          : 'انتبه — أصبحت الآن في المستوى البرونزي. حسّن نسبة القبول والإتمام والالتزام بمواعيد الورديات للارتقاء مجدداً إلى الفضي أو الذهبي.';
      }
    } else if (newTier === DriverTier.GOLD) {
      title = 'Congratulations! You Reached the Gold Tier';
      titleAr = 'مبروك! وصلت إلى المستوى الذهبي';
      if (event.changeReason === DriverRankChangeReason.ADMIN_OVERRIDE) {
        body = `Congratulations! An administrator upgraded your badge to the Gold tier.${reasonSuffixEn} Enjoy your Gold tier perks and keep up the great work!`;
        bodyAr = `مبروك! قام المشرف بترقية مستواك إلى المستوى الذهبي.${reasonSuffixAr} استمتع بمزايا المستوى الذهبي وواصل هذا التميز!`;
      } else {
        body = scoreText
          ? `Outstanding performance! Your weekly score was ${scoreText}${periodSuffix}. You've earned the Gold badge — enjoy your Gold tier rewards and keep up the great work!`
          : "Outstanding performance! You've earned the Gold badge — enjoy your Gold tier rewards and keep up the great work!";
        bodyAr = scoreText
          ? `أداء رائع ومميز! حققت نسبة أداء أسبوعية ${scoreText}${periodSuffix}. حصلت على الشارة الذهبية — استمتع بمكافآت المستوى الذهبي وواصل هذا التميز!`
          : 'أداء رائع ومميز! حصلت على الشارة الذهبية — استمتع بمكافآت المستوى الذهبي وواصل هذا التميز!';
      }
    } else if (event.changeReason === DriverRankChangeReason.INACTIVE_DRIVER) {
      title = 'Weekly Badge: Silver Tier';
      titleAr = 'تحديث المستوى الأسبوعي: الفضي';
      body = `You had no qualifying activity last week${periodSuffix}, so your badge is set to Silver. Stay active and keep working hard to reach the Gold tier!`;
      bodyAr = `لم يكن لديك نشاط مؤهل الأسبوع الماضي${periodSuffix}، لذلك تم تعيين مستواك إلى الفضي. واصل العمل والالتزام للوصول إلى المستوى الذهبي!`;
    } else if (event.changeReason === DriverRankChangeReason.ADMIN_OVERRIDE) {
      title = "Good Job! You're Now in the Silver Tier";
      titleAr = 'أحسنت! أنت الآن في المستوى الفضي';
      body = `An administrator updated your badge to the Silver tier.${reasonSuffixEn} Keep working hard to reach the Gold tier!`;
      bodyAr = `قام المشرف بتحديث مستواك إلى الفضي.${reasonSuffixAr} واصل العمل الجاد للوصول إلى المستوى الذهبي!`;
    } else {
      title = "Good Job! You're Now in the Silver Tier";
      titleAr = 'أحسنت! أنت الآن في المستوى الفضي';
      body = scoreText
        ? `Good work — you're in the Silver tier with a ${scoreText} weekly score${periodSuffix}! Keep working hard and stay consistent to reach the Gold tier.`
        : "Good work — you're now in the Silver tier! Keep working hard and stay consistent to reach the Gold tier.";
      bodyAr = scoreText
        ? `أداء جيد — أنت الآن في المستوى الفضي بنسبة أداء أسبوعية ${scoreText}${periodSuffix}! واصل العمل الجاد والالتزام للوصول إلى المستوى الذهبي.`
        : 'أداء جيد — أنت الآن في المستوى الفضي! واصل العمل الجاد والالتزام للوصول إلى المستوى الذهبي.';
    }

    await this.socketService
      .emitToUser(event.driverUserId, WS_EVENTS.DRIVER_RANK_UPDATED, {
        driverId: event.driverId,
        previousTier: event.previousTier,
        newTier: event.newTier,
        performancePercentage: event.performancePercentage,
        periodKey: event.periodKey,
        changeReason: event.changeReason,
      })
      .catch((err: unknown) =>
        this.logger.error(
          `Failed to emit ${WS_EVENTS.DRIVER_RANK_UPDATED} socket event: ${err instanceof Error ? err.message : String(err)}`,
        ),
      );

    const rankDedupeSuffix =
      event.changeReason === DriverRankChangeReason.ADMIN_OVERRIDE
        ? `override_${Math.floor(Date.now() / 10_000)}`
        : (event.periodKey ?? 'weekly');
    await this.enqueueNotification(
      {
        userId: event.driverUserId,
        title,
        titleAr,
        body,
        bodyAr,
        type: NotificationType.SYSTEM,
        dedupeKey: `driver_rank:${event.driverId}:${newTier}:${rankDedupeSuffix}`,
        collapseKey: `driver_rank_${event.driverId}`,
        tag: `driver_rank_${event.driverId}`,
        data: {
          kind: 'driver_rank_updated',
          type: 'DRIVER_RANK_UPDATED',
          driverId: event.driverId,
          previousTier: event.previousTier,
          newTier: event.newTier,
          performancePercentage: event.performancePercentage,
          periodKey: event.periodKey,
          changeReason: event.changeReason,
        },
      },
      'driver rank notification',
    );
  }

  @OnEvent(EVENTS.DRIVER_RANK_EVALUATION_FAILED, { async: true })
  async handleRankEvaluationFailed(event: DriverRankEvaluationFailedEvent) {
    if (!this.prisma) return;
    try {
      const admins = await this.prisma.user.findMany({
        where: {
          role: { in: [Role.ADMIN, Role.SUPER_ADMIN] },
          isBanned: false,
          deletedAt: null,
        },
        select: { id: true },
      });

      if (admins.length === 0) return;

      const dtos = admins.map((admin) => ({
        userId: admin.id,
        title: 'Weekly Driver Ranking Failed',
        titleAr: 'فشل تقييم مستويات السائقين الأسبوعي',
        body: `Evaluation run for week ${event.periodKey} failed: ${event.errorMessage}. Open Driver Ranking to retry.`,
        bodyAr: `فشل تشغيل تقييم الأسبوع ${event.periodKey}: ${event.errorMessage}. افتح تصنيف السائقين لإعادة المحاولة.`,
        type: NotificationType.SYSTEM,
        dedupeKey: `driver_rank_failed:${event.runId}:${admin.id}`,
        collapseKey: `driver_rank_failed_${event.runId}`,
        tag: `driver_rank_failed_${event.runId}`,
        data: {
          kind: 'driver_rank_evaluation_failed',
          type: 'DRIVER_RANK_EVALUATION_FAILED',
          runId: event.runId,
          periodKey: event.periodKey,
        },
      }));

      await this.eventsQueue
        .add(
          EVENT_JOBS.CHAT_NOTIFICATIONS,
          { dtos },
          { jobId: `driver_rank_failed_${event.runId}` },
        )
        .catch((err: unknown) =>
          this.logger.error(
            `Failed to enqueue ranking failure notification batch (run ${event.runId}): ${err instanceof Error ? err.message : String(err)}`,
          ),
        );
    } catch (error: unknown) {
      this.logger.error(
        `Failed to notify admins about driver ranking failure: ${error instanceof Error ? error.message : String(error)}`,
      );
    }
  }

  @OnEvent(EVENTS.DRIVER_APPROVED, { async: true })
  async handleDriverApproved(event: DriverApprovedEvent) {
    if (!event.driverUserId) return;

    const bucket = Math.floor(Date.now() / 10_000);
    await this.enqueueNotification(
      {
        userId: event.driverUserId,
        title: 'Account Approved!',
        titleAr: 'تمت الموافقة على حسابك!',
        body: 'Your driver account has been approved. Open the app to sign in and start working.',
        bodyAr:
          'تمت الموافقة على حسابك كمندوب. افتح التطبيق لتسجيل الدخول والبدء في العمل.',
        type: NotificationType.SYSTEM,
        dedupeKey: `driver_approved:${event.driverId}:${bucket}`,
        collapseKey: `driver_approved_${event.driverId}`,
        tag: `driver_approved_${event.driverId}`,
        data: {
          kind: 'driver_status',
          type: 'DRIVER_APPROVED',
          driverId: event.driverId,
        },
      },
      `driver approved notification for driver ${event.driverId}`,
    );
  }
}
