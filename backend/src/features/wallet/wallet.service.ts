import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { randomUUID } from 'crypto';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import {
  WalletErrors,
  DriverErrors,
  CommonErrors,
} from 'src/common/constants/response.constants';
import {
  CreateMobileWalletDto,
  CreateWalletTopUpDto,
  ReviewWalletTopUpDto,
  ProcessManualTransactionDto,
  QuerySettlementLogsDto,
  SettlementLogCategory,
  SettlementLogStatusFilter,
  QueryPlatformTransactionsDto,
  PlatformTransactionSource,
} from './dto/wallet.dto';
import { EventEmitter2 } from '@nestjs/event-emitter';
import {
  VendorTransactionType,
  WalletTransactionType,
  Prisma,
  Role,
} from '@prisma/client';
import { StorageService } from '../../infrastructure/storage/storage.service';
import { CommonSuccess } from 'src/common/constants/response.constants';
import {
  DriverStatusChangedEvent,
  DriverWalletAdjustedEvent,
  VendorWalletAdjustedEvent,
  WalletTopUpReviewedEvent,
  WalletTopUpSubmittedEvent,
} from 'src/common/events';
import { EVENTS } from 'src/common/events/event-names';
import { DriverStatus } from '@prisma/client';
import { DriverManagersService } from '../drivers/driver-managers.service';
import {
  DRIVER_WALLET_TX_SELECT,
  sanitizeDriverWalletTransactionForDriver,
} from './helpers/driver-wallet-tx.helper';

@Injectable()
export class WalletService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly eventEmitter: EventEmitter2,
    private readonly storage: StorageService,
    private readonly driverManagersService: DriverManagersService,
  ) {}

  // ─── Admin: Manage Platform Wallets ───────────────────────────────────────

  async createPlatformWallet(dto: CreateMobileWalletDto) {
    return this.prisma.mobileWallet.create({
      data: {
        number: dto.number,
        type: dto.type,
        isActive: dto.isActive ?? true,
        isPlatform: true,
      },
    });
  }

  async getPlatformWallets(includeInactive = false) {
    return this.prisma.mobileWallet.findMany({
      where: {
        isPlatform: true,
        ...(includeInactive ? {} : { isActive: true }),
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async updatePlatformWallet(id: string, dto: Partial<CreateMobileWalletDto>) {
    const wallet = await this.prisma.mobileWallet.findUnique({
      where: { id, isPlatform: true },
    });
    if (!wallet)
      throw new NotFoundException(WalletErrors.PLATFORM_WALLET_NOT_FOUND);

    return this.prisma.mobileWallet.update({
      where: { id },
      data: dto,
    });
  }

  // ─── Driver: Personal Wallets ─────────────────────────────────────────────

  async addDriverWallet(driverUserId: string, dto: CreateMobileWalletDto) {
    const driver = await this.getDriver(driverUserId);
    return this.prisma.mobileWallet.create({
      data: {
        number: dto.number,
        type: dto.type,
        isActive: dto.isActive ?? true,
        isPlatform: false,
        driverId: driver.id,
      },
    });
  }

  async getDriverWallets(driverUserId: string) {
    const driver = await this.getDriver(driverUserId);
    return this.prisma.mobileWallet.findMany({
      where: { driverId: driver.id },
      orderBy: { createdAt: 'desc' },
    });
  }

  // ─── Driver: Top-Up Requests ──────────────────────────────────────────────

  async submitTopUpRequest(driverUserId: string, dto: CreateWalletTopUpDto) {
    const driver = await this.getDriver(driverUserId, true);

    const platformWallet = await this.prisma.mobileWallet.findUnique({
      where: { id: dto.platformWalletId, isPlatform: true, isActive: true },
    });
    if (!platformWallet)
      throw new NotFoundException(
        WalletErrors.PLATFORM_WALLET_NOT_FOUND_OR_INACTIVE,
      );

    // Prevent duplicate PENDING requests for the same driver — approving two
    // requests would credit the wallet twice for the same top-up.
    const existingPending = await this.prisma.walletTopUpRequest.findFirst({
      where: { driverId: driver.id, status: 'PENDING' },
    });
    if (existingPending) {
      throw new BadRequestException(WalletErrors.DUPLICATE_PENDING_REQUEST);
    }

    try {
      const request = await this.prisma.walletTopUpRequest.create({
        data: {
          driverId: driver.id,
          platformWalletId: platformWallet.id,
          amount: dto.amount,
          receiptUrl: dto.receiptUrl,
          status: 'PENDING',
        },
      });

      const driverName =
        (driver as { user?: { name?: string | null }; name?: string | null })
          .user?.name ||
        (driver as { name?: string | null }).name ||
        'Driver';

      this.eventEmitter.emit(
        EVENTS.WALLET_TOPUP_SUBMITTED,
        new WalletTopUpSubmittedEvent(
          request.id,
          driver.id,
          driver.userId,
          driverName,
          request.amount,
          platformWallet.type,
          platformWallet.number,
          request.receiptUrl,
        ),
      );

      return request;
    } catch (e: any) {
      // Lost a concurrent submit race against the partial unique index:
      // a PENDING request already exists.
      if (
        e instanceof Prisma.PrismaClientKnownRequestError &&
        e.code === 'P2002'
      ) {
        throw new BadRequestException(WalletErrors.DUPLICATE_PENDING_REQUEST);
      }
      throw e;
    }
  }

  async getMyTopUpRequests(driverUserId: string) {
    const driver = await this.getDriver(driverUserId);
    return this.prisma.walletTopUpRequest.findMany({
      where: { driverId: driver.id },
      include: {
        platformWallet: true,
        approvedBy: { select: { id: true, name: true } },
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async uploadReceipt(file: Express.Multer.File) {
    const receiptUrl = await this.storage.upload(file, 'receipts');
    return { receiptUrl, message: CommonSuccess.RESOURCE_UPDATED };
  }

  // ─── Admin: Review Top-Ups ────────────────────────────────────────────────

  async getPendingTopUpRequests() {
    const requests = await this.prisma.walletTopUpRequest.findMany({
      where: { status: 'PENDING' },
      include: {
        driver: {
          include: {
            user: {
              select: { id: true, name: true, phone: true, avatar: true },
            },
          },
        },
        platformWallet: true,
        approvedBy: { select: { id: true, name: true, role: true } },
      },
      orderBy: { createdAt: 'asc' },
    });
    return requests.map((r: any) => ({
      ...r,
      driver: r.driver
        ? {
            ...r.driver,
            avatar: r.driver.avatar ?? r.driver.user?.avatar ?? null,
          }
        : r.driver,
    }));
  }

  async getTopUpRequestById(requestId: string) {
    const request: any = await this.prisma.walletTopUpRequest.findUnique({
      where: { id: requestId },
      include: {
        driver: {
          include: {
            user: {
              select: { id: true, name: true, phone: true, avatar: true },
            },
          },
        },
        platformWallet: true,
        approvedBy: { select: { id: true, name: true, role: true } },
      },
    });

    if (!request) throw new NotFoundException(WalletErrors.REQUEST_NOT_FOUND);

    return {
      ...request,
      driver: request.driver
        ? {
            ...request.driver,
            avatar:
              request.driver.avatar ?? request.driver.user?.avatar ?? null,
          }
        : request.driver,
    };
  }

  async reviewTopUpRequest(
    actorUserId: string,
    requestId: string,
    dto: ReviewWalletTopUpDto,
  ) {
    const request = await this.prisma.walletTopUpRequest.findUnique({
      where: { id: requestId },
      include: {
        platformWallet: { select: { type: true, number: true } },
      },
    });

    if (!request) throw new NotFoundException(WalletErrors.REQUEST_NOT_FOUND);
    if (request.status !== 'PENDING')
      throw new BadRequestException(WalletErrors.REQUEST_ALREADY_PROCESSED);

    const trimmedNotes = dto.notes?.trim() || null;

    const { updated, unlockNotification, driverSummary } =
      await this.prisma.$transaction(async (tx) => {
        const updatedCount = await tx.walletTopUpRequest.updateMany({
          where: { id: requestId, status: 'PENDING' },
          data: {
            status: dto.status,
            approvedById: actorUserId,
            notes: trimmedNotes,
            reviewedAt: new Date(),
          },
        });

        if (updatedCount.count === 0) {
          throw new BadRequestException(WalletErrors.REQUEST_ALREADY_PROCESSED);
        }

        const updated = await tx.walletTopUpRequest.findUnique({
          where: { id: requestId },
        });

        let unlockNotification: {
          driverId: string;
          userId: string;
          prevStatus: DriverStatus;
          nextStatus: DriverStatus;
        } | null = null;
        let driverSummary: {
          userId: string;
          name: string;
          newBalance: number | null;
        } = {
          userId: '',
          name: 'Driver',
          newBalance: null,
        };

        if (dto.status === 'APPROVED') {
          await tx.$executeRaw`SELECT id FROM drivers WHERE id = ${request.driverId} FOR UPDATE`;

          const lockedDriver = await tx.driver.findUnique({
            where: { id: request.driverId },
            select: {
              id: true,
              userId: true,
              name: true,
              status: true,
              hasUnpaidCommission: true,
              ordersSinceSettlement: true,
              user: { select: { name: true } },
            },
          });

          const updatedDriver = await tx.driver.update({
            where: { id: request.driverId },
            data: { walletBalance: { increment: request.amount } },
            select: { walletBalance: true, userId: true, status: true },
          });

          driverSummary = {
            userId: lockedDriver?.userId ?? updatedDriver.userId ?? '',
            name:
              (lockedDriver as { user?: { name?: string | null } } | null)?.user
                ?.name ??
              lockedDriver?.name ??
              'Driver',
            newBalance: updatedDriver.walletBalance,
          };

          const settings = await tx.platformSetting.findFirst({
            select: {
              maxNegativeDriverBalance: true,
              driverSettlementOrderThreshold: true,
            },
          });
          const maxNegative = Number(settings?.maxNegativeDriverBalance ?? 500);
          const rawThreshold = settings?.driverSettlementOrderThreshold ?? 10;
          const settlementThreshold = Number.isFinite(Number(rawThreshold))
            ? Math.max(0, Number(rawThreshold))
            : 10;
          const newBalance = Number(updatedDriver.walletBalance ?? 0);
          const exceedsMaxNegative = newBalance < -maxNegative;
          const thresholdStillDue =
            settlementThreshold > 0 &&
            Number(lockedDriver?.ordersSinceSettlement ?? 0) >=
              settlementThreshold &&
            newBalance < 0;
          const isStillLocked = exceedsMaxNegative || thresholdStillDue;
          const isStillInDebt = newBalance < 0;

          let nextStatus = lockedDriver?.status ?? DriverStatus.OFFLINE;
          let statusUpdate: { status?: DriverStatus } = {};
          if (
            !exceedsMaxNegative &&
            lockedDriver?.status === DriverStatus.SUSPENDED &&
            lockedDriver?.hasUnpaidCommission
          ) {
            statusUpdate = { status: DriverStatus.OFFLINE };
            nextStatus = DriverStatus.OFFLINE;
          }

          // Restart the settlement cycle only once the debt is cleared (balance >= 0),
          // so partial payments do not prematurely reset ordersSinceSettlement.
          const cycleData = isStillInDebt ? {} : { ordersSinceSettlement: 0 };

          await tx.driver.update({
            where: { id: request.driverId },
            data: {
              hasUnpaidCommission: isStillLocked,
              ...cycleData,
              ...statusUpdate,
            },
          });

          await tx.driverWalletTransaction.create({
            data: {
              driverId: request.driverId,
              type: 'ADJUSTMENT',
              amount: request.amount,
              balanceAfter: updatedDriver.walletBalance,
              description: 'Approved Top-up transfer',
              note: trimmedNotes,
              referenceId: request.id,
              idempotencyKey: `topup:${request.id}`,
            },
          });

          if (lockedDriver?.hasUnpaidCommission && !isStillLocked) {
            unlockNotification = {
              driverId: lockedDriver.id,
              userId: lockedDriver.userId,
              prevStatus: lockedDriver.status,
              nextStatus,
            };
          }
        } else {
          const driverRow = await tx.driver?.findUnique?.({
            where: { id: request.driverId },
            select: {
              userId: true,
              name: true,
              walletBalance: true,
              user: { select: { name: true } },
            },
          });
          driverSummary = {
            userId: driverRow?.userId ?? '',
            name:
              (driverRow as { user?: { name?: string | null } } | null)?.user
                ?.name ??
              driverRow?.name ??
              'Driver',
            newBalance: driverRow?.walletBalance ?? null,
          };
        }

        return { updated, unlockNotification, driverSummary };
      });

    if (unlockNotification) {
      this.eventEmitter.emit(
        EVENTS.DRIVER_STATUS_CHANGED,
        new DriverStatusChangedEvent(
          unlockNotification.driverId,
          unlockNotification.userId,
          unlockNotification.prevStatus,
          unlockNotification.nextStatus,
          'UNPAID_COMMISSION_SETTLED',
        ),
      );
    }

    const reqWithWallet = request;

    if (driverSummary.userId) {
      this.eventEmitter.emit(
        EVENTS.WALLET_TOPUP_REVIEWED,
        new WalletTopUpReviewedEvent(
          request.id,
          request.driverId,
          driverSummary.userId,
          driverSummary.name,
          actorUserId,
          dto.status,
          request.amount,
          trimmedNotes,
          driverSummary.newBalance,
          reqWithWallet.platformWallet?.type ?? null,
          reqWithWallet.platformWallet?.number ?? null,
          Boolean(unlockNotification),
        ),
      );
    }

    return {
      message: CommonSuccess.RESOURCE_UPDATED,
      data: updated,
    };
  }

  // ─── Admin: Manual Transactions ───────────────────────────────────────────

  async processVendorTransaction(
    vendorId: string,
    dto: ProcessManualTransactionDto,
  ) {
    const vendor = await this.prisma.vendor.findUnique({
      where: { id: vendorId },
    });
    if (!vendor) throw new NotFoundException(WalletErrors.VENDOR_NOT_FOUND);

    const type = this.normalizeVendorType(dto.type);
    if (
      !Object.values(VendorTransactionType).includes(
        type as VendorTransactionType,
      )
    ) {
      throw new BadRequestException(WalletErrors.INVALID_TRANSACTION_TYPE);
    }

    const { orderId, referenceId } = await this.resolveOrderRelation(
      dto.referenceId,
      vendorId,
      'vendor',
    );

    if (dto.idempotencyKey?.startsWith('settle:')) {
      throw new BadRequestException(WalletErrors.INVALID_TRANSACTION_TYPE);
    }
    const effectiveIdempotencyKey =
      dto.idempotencyKey ?? `admin:vendor:${vendorId}:${randomUUID()}`;

    // Idempotency: a retried/double-submitted request with the same key must
    // not create a second ledger row (or move the balance twice).
    if (dto.idempotencyKey) {
      const existing = await this.prisma.vendorWalletTransaction.findUnique({
        where: {
          vendorId_idempotencyKey: {
            vendorId,
            idempotencyKey: dto.idempotencyKey,
          },
        },
      });
      if (existing) {
        return {
          message: CommonSuccess.RESOURCE_UPDATED,
          data: existing,
        };
      }
    }

    // Guard: never allow vendor wallet balance to drop below zero (prevents overdraft debt).
    if (dto.amount < 0) {
      if (Number(vendor.walletBalance ?? 0) + dto.amount < 0) {
        throw new BadRequestException(WalletErrors.NEGATIVE_BALANCE_EXCEEDED);
      }
    }

    const txResult = await this.prisma.$transaction(async (tx) => {
      // Explicit row lock first to serialize concurrent manual adjustments and retries.
      const lockedRows: any = await tx.$queryRaw`
        SELECT "walletBalance" FROM "vendors" WHERE "id" = ${vendorId} FOR UPDATE
      `;
      if (dto.idempotencyKey) {
        const existingInTx = await tx.vendorWalletTransaction.findUnique({
          where: {
            vendorId_idempotencyKey: {
              vendorId,
              idempotencyKey: dto.idempotencyKey,
            },
          },
        });
        if (existingInTx) {
          return {
            message: CommonSuccess.RESOURCE_UPDATED,
            data: existingInTx,
          };
        }
      }

      if (dto.amount < 0) {
        const currentBalance = Number(lockedRows?.[0]?.walletBalance ?? 0);
        if (currentBalance + dto.amount < 0) {
          throw new BadRequestException(WalletErrors.NEGATIVE_BALANCE_EXCEEDED);
        }
      }

      const updatedVendor = await tx.vendor.update({
        where: { id: vendorId },
        data: { walletBalance: { increment: dto.amount } },
        select: { walletBalance: true },
      });

      if (dto.amount < 0 && Number(updatedVendor.walletBalance) < 0) {
        throw new BadRequestException(WalletErrors.NEGATIVE_BALANCE_EXCEEDED);
      }

      const trimmedNote = (dto.note ?? dto.description)?.trim() || null;

      return tx.vendorWalletTransaction.create({
        data: {
          vendorId,
          type: type as VendorTransactionType,
          amount: dto.amount,
          balanceAfter: updatedVendor.walletBalance,
          description: trimmedNote || 'Manual Admin Transaction',
          orderId,
          referenceId,
          idempotencyKey: effectiveIdempotencyKey,
        },
      });
    });

    if (
      txResult &&
      typeof txResult === 'object' &&
      'vendorId' in txResult &&
      'id' in txResult
    ) {
      this.eventEmitter?.emit?.(
        EVENTS.VENDOR_WALLET_ADJUSTED,
        new VendorWalletAdjustedEvent(
          vendorId,
          txResult.id,
          type,
          dto.amount,
          Number(txResult.balanceAfter ?? 0),
          (dto.note ?? dto.description)?.trim() || null,
        ),
      );
    }

    return txResult;
  }

  async processDriverTransaction(
    driverId: string,
    dto: ProcessManualTransactionDto,
    actor?: any,
  ) {
    const driver = await this.prisma.driver.findUnique({
      where: { id: driverId },
    });
    if (!driver) throw new NotFoundException(WalletErrors.DRIVER_NOT_FOUND);

    if (actor?.role === Role.DRIVER_MANAGER) {
      // A driver manager may only touch the drivers assigned to them, not any
      // driver in the platform.
      await this.driverManagersService.assertManagesDriver(actor.sub, driverId);
      const normalized = (dto.type || '').toString().toUpperCase();
      // Driver managers cannot adjust wallets - they can ONLY penalize / punish (deduct from wallet)
      if (normalized !== 'PENALTY') {
        throw new ForbiddenException(CommonErrors.FORBIDDEN);
      }
      if (dto.amount === 0) {
        throw new BadRequestException(WalletErrors.PENALTY_MUST_BE_POSITIVE);
      }
      // Force deduction (minus from wallet)
      dto.amount = -Math.abs(dto.amount);
    } else if ((dto.type || '').toString().toUpperCase() === 'PENALTY') {
      if (dto.amount === 0) {
        throw new BadRequestException(WalletErrors.PENALTY_MUST_BE_POSITIVE);
      }
      // Penalties are always deductions
      dto.amount = -Math.abs(dto.amount);
    }

    const type = this.normalizeDriverType(dto.type);
    if (
      !Object.values(WalletTransactionType).includes(
        type as WalletTransactionType,
      )
    ) {
      throw new BadRequestException(WalletErrors.INVALID_TRANSACTION_TYPE);
    }

    const { orderId, referenceId } = await this.resolveOrderRelation(
      dto.referenceId,
      driverId,
      'driver',
    );

    // Guard: never push a driver below the configured negative-balance floor
    // (prevents runaway debt from a mistaken/abusive manual debit).
    if (dto.amount < 0) {
      const settings = await this.prisma.platformSetting.findFirst();
      const maxNegative = Number(settings?.maxNegativeDriverBalance ?? 500);
      const projected = Number(driver.walletBalance ?? 0) + dto.amount;
      if (projected < -maxNegative) {
        throw new BadRequestException(WalletErrors.NEGATIVE_BALANCE_EXCEEDED);
      }
    }

    if (dto.idempotencyKey?.startsWith('settle:')) {
      throw new BadRequestException(WalletErrors.INVALID_TRANSACTION_TYPE);
    }
    const effectiveIdempotencyKey =
      dto.idempotencyKey ?? `admin:driver:${driverId}:${randomUUID()}`;

    if (dto.idempotencyKey) {
      const existing = await this.prisma.driverWalletTransaction.findUnique({
        where: {
          driverId_idempotencyKey: {
            driverId,
            idempotencyKey: dto.idempotencyKey,
          },
        },
      });
      if (existing) {
        return {
          message: CommonSuccess.RESOURCE_UPDATED,
          data: existing,
        };
      }
    }

    let statusChangeEvent: DriverStatusChangedEvent | null = null;

    const txRecord = await this.prisma.$transaction(async (tx) => {
      // Explicit row lock first to serialize concurrent manual adjustments and retries.
      const lockedRows: any = await tx.$queryRaw`
        SELECT "walletBalance", "status", "hasUnpaidCommission", "ordersSinceSettlement", "userId"
        FROM "drivers" WHERE "id" = ${driverId} FOR UPDATE
      `;
      if (dto.idempotencyKey) {
        const existingInTx = await tx.driverWalletTransaction.findUnique({
          where: {
            driverId_idempotencyKey: {
              driverId,
              idempotencyKey: dto.idempotencyKey,
            },
          },
        });
        if (existingInTx) {
          return {
            earlyReturn: {
              message: CommonSuccess.RESOURCE_UPDATED,
              data: existingInTx,
            },
          };
        }
      }

      const lockedDriverRow = lockedRows?.[0];
      const settings =
        typeof tx.platformSetting?.findFirst === 'function'
          ? await tx.platformSetting.findFirst({
              select: {
                maxNegativeDriverBalance: true,
                driverSettlementOrderThreshold: true,
              },
            })
          : null;
      const maxNegative = Number(settings?.maxNegativeDriverBalance ?? 500);
      const rawThreshold = settings?.driverSettlementOrderThreshold ?? 10;
      const settlementThreshold = Number.isFinite(Number(rawThreshold))
        ? Math.max(0, Number(rawThreshold))
        : 10;

      if (dto.amount < 0) {
        const currentBalance = Number(
          lockedDriverRow?.walletBalance ?? driver.walletBalance ?? 0,
        );
        if (currentBalance + dto.amount < -maxNegative) {
          throw new BadRequestException(WalletErrors.NEGATIVE_BALANCE_EXCEEDED);
        }
      }

      const updatedDriver = await tx.driver.update({
        where: { id: driverId },
        data: { walletBalance: { increment: dto.amount } },
        select: { walletBalance: true },
      });

      const newBalance = Number(updatedDriver.walletBalance ?? 0);
      if (dto.amount < 0 && newBalance < -maxNegative) {
        throw new BadRequestException(WalletErrors.NEGATIVE_BALANCE_EXCEEDED);
      }

      const prevHasUnpaid = Boolean(
        lockedDriverRow?.hasUnpaidCommission ??
          (driver as { hasUnpaidCommission?: boolean }).hasUnpaidCommission ??
          false,
      );
      const prevOrdersSinceSettlement = Number(
        lockedDriverRow?.ordersSinceSettlement ??
          (driver as { ordersSinceSettlement?: number })
            .ordersSinceSettlement ??
          0,
      );
      const prevStatus = (lockedDriverRow?.status ??
        (driver as { status?: DriverStatus }).status) as
        | DriverStatus
        | undefined;
      const driverUserId = (lockedDriverRow?.userId ??
        (driver as { userId?: string }).userId ??
        '') as string;

      const exceedsMaxNegative = newBalance < -maxNegative;
      const settlementDue =
        settlementThreshold > 0 &&
        prevOrdersSinceSettlement >= settlementThreshold &&
        newBalance < 0;
      const nextHasUnpaid =
        newBalance >= 0
          ? false
          : exceedsMaxNegative ||
            settlementDue ||
            (prevHasUnpaid && dto.amount <= 0);

      const syncData: Prisma.DriverUpdateInput = {};
      if (nextHasUnpaid !== prevHasUnpaid) {
        syncData.hasUnpaidCommission = nextHasUnpaid;
      }
      if (newBalance >= 0 && prevOrdersSinceSettlement > 0) {
        syncData.ordersSinceSettlement = 0;
      }
      if (exceedsMaxNegative && prevStatus !== DriverStatus.SUSPENDED) {
        syncData.status = DriverStatus.SUSPENDED;
        if (driverUserId && prevStatus) {
          statusChangeEvent = new DriverStatusChangedEvent(
            driverId,
            driverUserId,
            prevStatus,
            DriverStatus.SUSPENDED,
            'MAX_NEGATIVE_BALANCE_EXCEEDED',
          );
        }
      } else if (
        !exceedsMaxNegative &&
        !nextHasUnpaid &&
        prevHasUnpaid &&
        prevStatus === DriverStatus.SUSPENDED
      ) {
        syncData.status = DriverStatus.OFFLINE;
        if (driverUserId) {
          statusChangeEvent = new DriverStatusChangedEvent(
            driverId,
            driverUserId,
            DriverStatus.SUSPENDED,
            DriverStatus.OFFLINE,
            'UNPAID_COMMISSION_SETTLED',
          );
        }
      }

      if (Object.keys(syncData).length > 0) {
        await tx.driver.update({
          where: { id: driverId },
          data: syncData,
        });
      }

      const trimmedNote = (dto.note ?? dto.description)?.trim() || null;

      const createdTx = await tx.driverWalletTransaction.create({
        data: {
          driverId,
          type: type as WalletTransactionType,
          amount: dto.amount,
          balanceAfter: updatedDriver.walletBalance,
          description: trimmedNote || 'Manual Admin Transaction',
          note: trimmedNote,
          isManualAdjustment: true,
          orderId,
          referenceId,
          idempotencyKey: effectiveIdempotencyKey,
        },
      });
      return { createdTx, driverUserId, newBalance };
    });

    if ('earlyReturn' in txRecord && txRecord.earlyReturn) {
      return txRecord.earlyReturn;
    }

    if (statusChangeEvent) {
      this.eventEmitter?.emit?.(EVENTS.DRIVER_STATUS_CHANGED, statusChangeEvent);
    }

    if (txRecord.driverUserId) {
      this.eventEmitter?.emit?.(
        EVENTS.DRIVER_WALLET_ADJUSTED,
        new DriverWalletAdjustedEvent(
          driverId,
          txRecord.driverUserId,
          txRecord.createdTx.id,
          type,
          dto.amount,
          txRecord.newBalance,
          txRecord.createdTx.note ?? null,
        ),
      );
    }

    return txRecord.createdTx;
  }

  // ─── Transaction History ──────────────────────────────────────────────────

  async getVendorTransactions(vendorId: string, skip = 0, take = 50) {
    return this.prisma.vendorWalletTransaction.findMany({
      where: { vendorId },
      orderBy: { createdAt: 'desc' },
      skip,
      take,
    });
  }

  async getDriverTransactions(userId: string, skip = 0, take = 50) {
    const driver = await this.getDriver(userId);
    const transactions = await this.prisma.driverWalletTransaction.findMany({
      where: { driverId: driver.id },
      orderBy: { createdAt: 'desc' },
      skip,
      take,
      select: {
        ...DRIVER_WALLET_TX_SELECT,
        order: { select: { id: true, orderNumber: true } },
      },
    });
    return transactions.map((tx) =>
      sanitizeDriverWalletTransactionForDriver(tx),
    );
  }

  // ─── Private Helpers ──────────────────────────────────────────────────────

  /**
   * An admin-provided reference must never be stuffed into the orderId FK
   * unless it is a real order that belongs to the wallet owner. Anything else
   * is stored as a free-form reference so it cannot mark an unrelated order as
   * settled or attach a bogus ledger row to it.
   */
  private async resolveOrderRelation(
    reference: string | undefined,
    ownerId: string,
    ownerType: 'vendor' | 'driver',
  ): Promise<{ orderId: string | null; referenceId: string | null }> {
    if (!reference) return { orderId: null, referenceId: null };

    const order = await this.prisma.order.findUnique({
      where: { id: reference },
      select: {
        id: true,
        vendorFulfillments: { select: { vendorId: true } },
        deliveryGroups: {
          select: { primaryDriverId: true, assistDriverId: true },
        },
      },
    });

    if (
      order &&
      (ownerType === 'vendor'
        ? order.vendorFulfillments.some((f) => f.vendorId === ownerId)
        : order.deliveryGroups.some(
            (g) =>
              g.primaryDriverId === ownerId || g.assistDriverId === ownerId,
          ))
    ) {
      return { orderId: order.id, referenceId: null };
    }

    return { orderId: null, referenceId: reference };
  }

  private async getDriver(userId: string, includeUser = false) {
    const driver = await this.prisma.driver.findUnique({
      where: { userId },
      ...(includeUser
        ? { include: { user: { select: { id: true, name: true } } } }
        : {}),
    });
    if (!driver) throw new NotFoundException(DriverErrors.PROFILE_NOT_FOUND);
    return driver;
  }

  private normalizeDriverType(type: string) {
    const map: Record<string, string> = {
      TOP_UP: 'ADJUSTMENT',
      REFUND: 'ADJUSTMENT',
      CASH_COLLECTION: 'CASH_COLLECTED',
    };
    return map[type] ?? type;
  }

  // ─── Super Admin: Unified Settlement Log ──────────────────────────────────

  async getSettlementLogs(dto: QuerySettlementLogsDto = {}) {
    const category = dto.category ?? SettlementLogCategory.ALL;
    const statusFilter = dto.status ?? SettlementLogStatusFilter.ALL;
    const search = (dto.search ?? '').trim().toLowerCase();
    const page = Math.max(1, Number(dto.page ?? 1));
    const limit = Math.min(100, Math.max(1, Number(dto.limit ?? 30)));

    const fromDate = dto.from ? new Date(dto.from) : undefined;
    const toDate = dto.to ? new Date(dto.to) : undefined;
    const dateRange: Prisma.DateTimeFilter | undefined =
      fromDate || toDate
        ? {
            ...(fromDate && !Number.isNaN(fromDate.getTime())
              ? { gte: fromDate }
              : {}),
            ...(toDate && !Number.isNaN(toDate.getTime())
              ? { lte: toDate }
              : {}),
          }
        : undefined;

    const wantTopUps =
      category === SettlementLogCategory.ALL ||
      category === SettlementLogCategory.TOPUP_REQUEST;
    const wantDriverTx =
      category === SettlementLogCategory.ALL ||
      category === SettlementLogCategory.DRIVER_SETTLEMENT;
    const wantVendorTx =
      category === SettlementLogCategory.ALL ||
      category === SettlementLogCategory.VENDOR_SETTLEMENT;
    const wantManagerTx =
      category === SettlementLogCategory.ALL ||
      category === SettlementLogCategory.DRIVER_MANAGER_SETTLEMENT;

    // Fetch a bounded recent window per source (up to 500 each) so unified
    // cross-table chronological sorting & totals stay fast and deterministic.
    const perSourceTake = 500;

    const [
      topUpRows,
      driverTxRows,
      vendorTxRows,
      managerTxRows,
      allDrivers,
      allVendors,
    ] = await Promise.all([
        wantTopUps
          ? this.prisma.walletTopUpRequest.findMany({
              where: {
                ...(dateRange ? { createdAt: dateRange } : {}),
              },
              include: {
                driver: {
                  select: {
                    id: true,
                    name: true,
                    avatar: true,
                    user: {
                      select: { id: true, name: true, phone: true, avatar: true },
                    },
                  },
                },
                platformWallet: {
                  select: { id: true, type: true, number: true },
                },
                approvedBy: {
                  select: { id: true, name: true, role: true },
                },
              },
              orderBy: { createdAt: 'desc' },
              take: perSourceTake,
            })
          : Promise.resolve([]),

        wantDriverTx
          ? this.prisma.driverWalletTransaction.findMany({
              where: {
                ...(dateRange ? { createdAt: dateRange } : {}),
                OR: [
                  { isManualAdjustment: true },
                  {
                    type: {
                      in: [
                        WalletTransactionType.PAYOUT,
                        WalletTransactionType.ADJUSTMENT,
                        WalletTransactionType.PENALTY,
                        WalletTransactionType.BONUS,
                      ],
                    },
                  },
                ],
                AND: [
                  {
                    OR: [
                      { idempotencyKey: null },
                      {
                        NOT: {
                          OR: [
                            { idempotencyKey: { startsWith: 'topup:' } },
                            { idempotencyKey: { startsWith: 'settle:' } },
                          ],
                        },
                      },
                    ],
                  },
                ],
              },
              include: {
                driver: {
                  select: {
                    id: true,
                    name: true,
                    avatar: true,
                    user: {
                      select: { id: true, name: true, phone: true, avatar: true },
                    },
                  },
                },
              },
              orderBy: { createdAt: 'desc' },
              take: perSourceTake,
            })
          : Promise.resolve([]),

        wantVendorTx
          ? this.prisma.vendorWalletTransaction.findMany({
              where: {
                ...(dateRange ? { createdAt: dateRange } : {}),
                type: {
                  in: [
                    VendorTransactionType.PAYOUT,
                    VendorTransactionType.REFUND,
                    VendorTransactionType.ADJUSTMENT,
                  ],
                },
              },
              include: {
                vendor: {
                  select: {
                    id: true,
                    storeName: true,
                    storeNameAr: true,
                    phone: true,
                    logo: true,
                  },
                },
              },
              orderBy: { createdAt: 'desc' },
              take: perSourceTake,
            })
          : Promise.resolve([]),

        wantManagerTx
          ? this.prisma.driverManagerWalletTransaction.findMany({
              where: {
                ...(dateRange ? { createdAt: dateRange } : {}),
                type: { in: ['PAYOUT', 'ADJUSTMENT'] },
              },
              include: {
                manager: {
                  select: {
                    id: true,
                    user: {
                      select: { id: true, name: true, phone: true, avatar: true },
                    },
                  },
                },
                processedBy: {
                  select: { id: true, name: true, role: true },
                },
              },
              orderBy: { createdAt: 'desc' },
              take: perSourceTake,
            })
          : Promise.resolve([]),

        typeof this.prisma.driver?.findMany === 'function'
          ? this.prisma.driver.findMany({
              where: { deletedAt: null },
              select: {
                id: true,
                name: true,
                avatar: true,
                walletBalance: true,
                hasUnpaidCommission: true,
                ordersSinceSettlement: true,
                user: {
                  select: { name: true, phone: true, avatar: true },
                },
              },
              take: perSourceTake,
            })
          : Promise.resolve([]),

        typeof this.prisma.vendor?.findMany === 'function'
          ? this.prisma.vendor.findMany({
              where: { deletedAt: null },
              select: {
                id: true,
                storeName: true,
                storeNameAr: true,
                phone: true,
                logo: true,
                walletBalance: true,
              },
              take: perSourceTake,
            })
          : Promise.resolve([]),
      ]);

    type SettlementLogEntry = {
      id: string;
      category: SettlementLogCategory;
      type: string;
      status: 'APPROVED' | 'REJECTED' | 'PENDING' | 'COMPLETED';
      amount: number;
      balanceAfter: number | null;
      entityId: string;
      entityType: 'DRIVER' | 'VENDOR' | 'DRIVER_MANAGER';
      entityName: string;
      entityNameAr: string;
      entityPhone: string | null;
      entityAvatar: string | null;
      actorName: string | null;
      actorRole: string | null;
      platformWalletNumber: string | null;
      platformWalletType: string | null;
      receiptUrl: string | null;
      notes: string | null;
      referenceId: string | null;
      createdAt: string;
      timestampMs: number;
    };

    const entries: SettlementLogEntry[] = [];

    for (const r of topUpRows as any[]) {
      const driverName =
        r.driver?.name || r.driver?.user?.name || 'Driver';
      const ts = r.reviewedAt ?? r.createdAt;
      const dateObj = ts ? new Date(ts) : new Date(0);
      const status = (r.status ?? 'PENDING') as
        | 'APPROVED'
        | 'REJECTED'
        | 'PENDING';
      entries.push({
        id: `topup:${r.id}`,
        category: SettlementLogCategory.TOPUP_REQUEST,
        type: `TOPUP_${status}`,
        status,
        amount: Number(r.amount ?? 0),
        balanceAfter: null,
        entityId: r.driverId,
        entityType: 'DRIVER',
        entityName: driverName,
        entityNameAr: driverName,
        entityPhone: r.driver?.user?.phone ?? null,
        entityAvatar: r.driver?.avatar ?? r.driver?.user?.avatar ?? null,
        actorName: r.approvedBy?.name ?? null,
        actorRole: r.approvedBy?.role ?? null,
        platformWalletNumber: r.platformWallet?.number ?? null,
        platformWalletType: r.platformWallet?.type ?? null,
        receiptUrl: r.receiptUrl ?? null,
        notes: r.notes ?? null,
        referenceId: r.id,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    for (const tx of driverTxRows as any[]) {
      const driverName =
        tx.driver?.name || tx.driver?.user?.name || 'Driver';
      const dateObj = tx.createdAt ? new Date(tx.createdAt) : new Date(0);
      entries.push({
        id: `driver_tx:${tx.id}`,
        category: SettlementLogCategory.DRIVER_SETTLEMENT,
        type: String(tx.type ?? 'ADJUSTMENT'),
        status: 'COMPLETED',
        amount: Number(tx.amount ?? 0),
        balanceAfter:
          tx.balanceAfter != null ? Number(tx.balanceAfter) : null,
        entityId: tx.driverId,
        entityType: 'DRIVER',
        entityName: driverName,
        entityNameAr: driverName,
        entityPhone: tx.driver?.user?.phone ?? null,
        entityAvatar: tx.driver?.avatar ?? tx.driver?.user?.avatar ?? null,
        actorName: null,
        actorRole: null,
        platformWalletNumber: null,
        platformWalletType: null,
        receiptUrl: null,
        notes: tx.note || tx.description || null,
        referenceId: tx.referenceId ?? tx.orderId ?? tx.id,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    for (const tx of vendorTxRows as any[]) {
      const storeName = tx.vendor?.storeName || tx.vendor?.storeNameAr || 'Vendor';
      const storeNameAr = tx.vendor?.storeNameAr || storeName;
      const dateObj = tx.createdAt ? new Date(tx.createdAt) : new Date(0);
      entries.push({
        id: `vendor_tx:${tx.id}`,
        category: SettlementLogCategory.VENDOR_SETTLEMENT,
        type: String(tx.type ?? 'PAYOUT'),
        status: 'COMPLETED',
        amount: Number(tx.amount ?? 0),
        balanceAfter:
          tx.balanceAfter != null ? Number(tx.balanceAfter) : null,
        entityId: tx.vendorId,
        entityType: 'VENDOR',
        entityName: storeName,
        entityNameAr: storeNameAr,
        entityPhone: tx.vendor?.phone ?? null,
        entityAvatar: tx.vendor?.logo ?? null,
        actorName: null,
        actorRole: null,
        platformWalletNumber: null,
        platformWalletType: null,
        receiptUrl: null,
        notes: tx.description ?? null,
        referenceId: tx.referenceId ?? tx.orderId ?? tx.id,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    for (const tx of managerTxRows as any[]) {
      const managerName = tx.manager?.user?.name || 'Driver Manager';
      const dateObj = tx.createdAt ? new Date(tx.createdAt) : new Date(0);
      entries.push({
        id: `manager_tx:${tx.id}`,
        category: SettlementLogCategory.DRIVER_MANAGER_SETTLEMENT,
        type: String(tx.type ?? 'PAYOUT'),
        status: 'COMPLETED',
        amount: Number(tx.amount ?? 0),
        balanceAfter:
          tx.balanceAfter != null ? Number(tx.balanceAfter) : null,
        entityId: tx.managerId,
        entityType: 'DRIVER_MANAGER',
        entityName: managerName,
        entityNameAr: managerName,
        entityPhone: tx.manager?.user?.phone ?? null,
        entityAvatar: tx.manager?.user?.avatar ?? null,
        actorName: tx.processedBy?.name ?? null,
        actorRole: tx.processedBy?.role ?? null,
        platformWalletNumber: null,
        platformWalletType: null,
        receiptUrl: tx.receiptUrl ?? null,
        notes: tx.description ?? null,
        referenceId: tx.referenceId ?? tx.id,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    let filtered = entries;

    if (statusFilter !== SettlementLogStatusFilter.ALL) {
      filtered = filtered.filter((e) => e.status === statusFilter);
    }

    if (search.length > 0) {
      filtered = filtered.filter((e) => {
        const haystack = [
          e.entityName,
          e.entityNameAr,
          e.entityPhone,
          e.actorName,
          e.notes,
          e.platformWalletNumber,
          e.type,
          e.referenceId,
        ]
          .filter(Boolean)
          .join(' ')
          .toLowerCase();
        return haystack.includes(search);
      });
    }

    filtered.sort((a, b) => b.timestampMs - a.timestampMs);

    let driverTopUpsApprovedTotal = 0;
    let driverTopUpsApprovedCount = 0;
    let driverTopUpsRejectedCount = 0;
    let driverTopUpsPendingCount = 0;
    let vendorPayoutsTotal = 0;
    let driverAdjustmentsTotal = 0;
    let driverManagerPayoutsTotal = 0;

    for (const e of filtered) {
      if (e.category === SettlementLogCategory.TOPUP_REQUEST) {
        if (e.status === 'APPROVED') {
          driverTopUpsApprovedTotal += Math.abs(e.amount);
          driverTopUpsApprovedCount++;
        } else if (e.status === 'REJECTED') {
          driverTopUpsRejectedCount++;
        } else if (e.status === 'PENDING') {
          driverTopUpsPendingCount++;
        }
      } else if (e.category === SettlementLogCategory.VENDOR_SETTLEMENT) {
        vendorPayoutsTotal += Math.abs(e.amount);
      } else if (e.category === SettlementLogCategory.DRIVER_SETTLEMENT) {
        driverAdjustmentsTotal += e.amount;
      } else if (
        e.category === SettlementLogCategory.DRIVER_MANAGER_SETTLEMENT
      ) {
        driverManagerPayoutsTotal += Math.abs(e.amount);
      }
    }

    // Build authoritative per-account debt & payment status overview:
    // who owes money, total owed, who paid vs who hasn't, and total settled.
    const paidByAccount = new Map<
      string,
      { totalPaid: number; settlementCount: number; lastSettledMs: number; lastSettledAt: string | null }
    >();

    const recordAccountPayment = (key: string, amount: number, createdAt: string, tsMs: number) => {
      if (amount <= 0) return;
      const cur = paidByAccount.get(key) ?? {
        totalPaid: 0,
        settlementCount: 0,
        lastSettledMs: 0,
        lastSettledAt: null,
      };
      cur.totalPaid += amount;
      cur.settlementCount += 1;
      if (tsMs >= cur.lastSettledMs) {
        cur.lastSettledMs = tsMs;
        cur.lastSettledAt = createdAt;
      }
      paidByAccount.set(key, cur);
    };

    for (const e of entries) {
      if (e.category === SettlementLogCategory.TOPUP_REQUEST && e.status === 'APPROVED') {
        recordAccountPayment(`${e.entityType}:${e.entityId}`, Math.abs(e.amount), e.createdAt, e.timestampMs);
      } else if (e.category === SettlementLogCategory.DRIVER_SETTLEMENT && e.amount > 0) {
        recordAccountPayment(`${e.entityType}:${e.entityId}`, e.amount, e.createdAt, e.timestampMs);
      } else if (e.category === SettlementLogCategory.VENDOR_SETTLEMENT && e.amount !== 0) {
        recordAccountPayment(`${e.entityType}:${e.entityId}`, Math.abs(e.amount), e.createdAt, e.timestampMs);
      }
    }

    type AccountSettlementStatus = {
      entityId: string;
      entityType: 'DRIVER' | 'VENDOR';
      entityName: string;
      entityNameAr: string;
      entityPhone: string | null;
      entityAvatar: string | null;
      walletBalance: number;
      owedAmount: number;
      totalPaid: number;
      settlementCount: number;
      lastSettledAt: string | null;
      hasUnpaidCommission: boolean;
      ordersSinceSettlement: number;
      paymentStatus: 'UNSETTLED' | 'PARTIALLY_SETTLED' | 'SETTLED';
    };

    const accounts: AccountSettlementStatus[] = [];

    for (const d of allDrivers as any[]) {
      const balance = Number(d.walletBalance ?? 0);
      const owedAmount = balance < 0 ? Math.abs(balance) : 0;
      const paidInfo = paidByAccount.get(`DRIVER:${d.id}`);
      const totalPaid = paidInfo?.totalPaid ?? 0;
      const settlementCount = paidInfo?.settlementCount ?? 0;
      const hasUnpaidCommission = Boolean(d.hasUnpaidCommission);
      if (owedAmount === 0 && totalPaid === 0 && !hasUnpaidCommission) continue;

      const driverName = d.name || d.user?.name || 'Driver';
      const paymentStatus: AccountSettlementStatus['paymentStatus'] =
        owedAmount > 0
          ? totalPaid > 0
            ? 'PARTIALLY_SETTLED'
            : 'UNSETTLED'
          : 'SETTLED';

      accounts.push({
        entityId: d.id,
        entityType: 'DRIVER',
        entityName: driverName,
        entityNameAr: driverName,
        entityPhone: d.user?.phone ?? null,
        entityAvatar: d.avatar ?? d.user?.avatar ?? null,
        walletBalance: balance,
        owedAmount,
        totalPaid,
        settlementCount,
        lastSettledAt: paidInfo?.lastSettledAt ?? null,
        hasUnpaidCommission,
        ordersSinceSettlement: Number(d.ordersSinceSettlement ?? 0),
        paymentStatus,
      });
    }

    for (const v of allVendors as any[]) {
      const balance = Number(v.walletBalance ?? 0);
      const owedAmount = balance < 0 ? Math.abs(balance) : 0;
      const paidInfo = paidByAccount.get(`VENDOR:${v.id}`);
      const totalPaid = paidInfo?.totalPaid ?? 0;
      const settlementCount = paidInfo?.settlementCount ?? 0;
      if (owedAmount === 0 && totalPaid === 0) continue;

      const nameEn = v.storeName || v.storeNameAr || 'Vendor';
      const nameAr = v.storeNameAr || v.storeName || 'متجر';
      const paymentStatus: AccountSettlementStatus['paymentStatus'] =
        owedAmount > 0
          ? totalPaid > 0
            ? 'PARTIALLY_SETTLED'
            : 'UNSETTLED'
          : 'SETTLED';

      accounts.push({
        entityId: v.id,
        entityType: 'VENDOR',
        entityName: nameEn,
        entityNameAr: nameAr,
        entityPhone: v.phone ?? null,
        entityAvatar: v.logo ?? null,
        walletBalance: balance,
        owedAmount,
        totalPaid,
        settlementCount,
        lastSettledAt: paidInfo?.lastSettledAt ?? null,
        hasUnpaidCommission: false,
        ordersSinceSettlement: 0,
        paymentStatus,
      });
    }

    const filteredAccounts =
      search.length > 0
        ? accounts.filter((a) =>
            [a.entityName, a.entityNameAr, a.entityPhone]
              .filter(Boolean)
              .join(' ')
              .toLowerCase()
              .includes(search),
          )
        : accounts;

    filteredAccounts.sort((a, b) => {
      if (b.owedAmount !== a.owedAmount) return b.owedAmount - a.owedAmount;
      return b.totalPaid - a.totalPaid;
    });

    let totalOwedAmount = 0;
    let totalAccountsPaidAmount = 0;
    let debtorCount = 0;
    let unsettledCount = 0;
    let partiallySettledCount = 0;
    let settledCount = 0;

    for (const a of filteredAccounts) {
      totalOwedAmount += a.owedAmount;
      totalAccountsPaidAmount += a.totalPaid;
      if (a.owedAmount > 0) debtorCount++;
      if (a.paymentStatus === 'UNSETTLED') unsettledCount++;
      else if (a.paymentStatus === 'PARTIALLY_SETTLED') partiallySettledCount++;
      else settledCount++;
    }

    const totalSettledAmount =
      driverTopUpsApprovedTotal +
      vendorPayoutsTotal +
      driverManagerPayoutsTotal +
      Math.max(0, driverAdjustmentsTotal);

    const total = filtered.length;
    const totalPages = Math.max(1, Math.ceil(total / limit));
    const startIdx = (page - 1) * limit;
    const items = filtered
      .slice(startIdx, startIdx + limit)
      .map(({ timestampMs: _ts, ...rest }) => rest);

    return {
      items,
      total,
      page,
      limit,
      totalPages,
      summary: {
        totalCount: total,
        driverTopUpsApprovedTotal,
        driverTopUpsApprovedCount,
        driverTopUpsRejectedCount,
        driverTopUpsPendingCount,
        vendorPayoutsTotal,
        driverAdjustmentsTotal,
        driverManagerPayoutsTotal,
        totalOwedAmount,
        totalSettledAmount,
      },
      debtOverview: {
        totalOwedAmount,
        totalSettledAmount,
        totalAccountsPaidAmount,
        debtorCount,
        unsettledCount,
        partiallySettledCount,
        settledCount,
        accounts: filteredAccounts,
      },
    };
  }

  // ─── Admin / Super Admin: Unified Platform Recent Transactions ────────────

  async getPlatformTransactions(dto: QueryPlatformTransactionsDto = {}) {
    const source = dto.source ?? PlatformTransactionSource.ALL;
    const typeFilter = (dto.type ?? '').trim().toUpperCase();
    const search = (dto.search ?? '').trim().toLowerCase();
    const page = Math.max(1, Number(dto.page ?? 1));
    const limit = Math.min(100, Math.max(1, Number(dto.limit ?? 30)));

    const fromDate = dto.from ? new Date(dto.from) : undefined;
    const toDate = dto.to ? new Date(dto.to) : undefined;
    const dateRange: Prisma.DateTimeFilter | undefined =
      fromDate || toDate
        ? {
            ...(fromDate && !Number.isNaN(fromDate.getTime())
              ? { gte: fromDate }
              : {}),
            ...(toDate && !Number.isNaN(toDate.getTime())
              ? { lte: toDate }
              : {}),
          }
        : undefined;

    const wantDriver =
      source === PlatformTransactionSource.ALL ||
      source === PlatformTransactionSource.DRIVER;
    const wantVendor =
      source === PlatformTransactionSource.ALL ||
      source === PlatformTransactionSource.VENDOR;
    const wantManager =
      source === PlatformTransactionSource.ALL ||
      source === PlatformTransactionSource.DRIVER_MANAGER;

    const perSourceTake = 500;

    const [driverRows, vendorRows, managerRows] = await Promise.all([
      wantDriver
        ? this.prisma.driverWalletTransaction.findMany({
            where: {
              ...(dateRange ? { createdAt: dateRange } : {}),
            },
            include: {
              driver: {
                select: {
                  id: true,
                  name: true,
                  avatar: true,
                  user: {
                    select: { id: true, name: true, phone: true, avatar: true },
                  },
                },
              },
              order: {
                select: { id: true, orderNumber: true },
              },
            },
            orderBy: { createdAt: 'desc' },
            take: perSourceTake,
          })
        : Promise.resolve([]),

      wantVendor
        ? this.prisma.vendorWalletTransaction.findMany({
            where: {
              ...(dateRange ? { createdAt: dateRange } : {}),
            },
            include: {
              vendor: {
                select: {
                  id: true,
                  storeName: true,
                  storeNameAr: true,
                  phone: true,
                  logo: true,
                },
              },
              order: {
                select: { id: true, orderNumber: true },
              },
              fulfillment: {
                select: {
                  vendorBranch: { select: { name: true, nameAr: true } },
                },
              },
            },
            orderBy: { createdAt: 'desc' },
            take: perSourceTake,
          })
        : Promise.resolve([]),

      wantManager
        ? this.prisma.driverManagerWalletTransaction.findMany({
            where: {
              ...(dateRange ? { createdAt: dateRange } : {}),
            },
            include: {
              manager: {
                select: {
                  id: true,
                  user: {
                    select: { id: true, name: true, phone: true, avatar: true },
                  },
                },
              },
              order: {
                select: { id: true, orderNumber: true },
              },
              processedBy: {
                select: { id: true, name: true, role: true },
              },
            },
            orderBy: { createdAt: 'desc' },
            take: perSourceTake,
          })
        : Promise.resolve([]),
    ]);

    type PlatformTxEntry = {
      id: string;
      source: 'DRIVER' | 'VENDOR' | 'DRIVER_MANAGER';
      type: string;
      amount: number;
      balanceAfter: number;
      entityId: string;
      entityName: string;
      entityNameAr: string;
      entityPhone: string | null;
      entityAvatar: string | null;
      orderId: string | null;
      orderNumber: string | null;
      branchName: string | null;
      branchNameAr: string | null;
      actorName: string | null;
      description: string | null;
      isManualAdjustment: boolean;
      referenceId: string | null;
      createdAt: string;
      timestampMs: number;
    };

    const entries: PlatformTxEntry[] = [];

    for (const r of driverRows as any[]) {
      const name = r.driver?.name || r.driver?.user?.name || 'Driver';
      const dateObj = r.createdAt ? new Date(r.createdAt) : new Date(0);
      entries.push({
        id: `driver:${r.id}`,
        source: 'DRIVER',
        type: String(r.type ?? ''),
        amount: Number(r.amount ?? 0),
        balanceAfter: Number(r.balanceAfter ?? 0),
        entityId: r.driverId,
        entityName: name,
        entityNameAr: name,
        entityPhone: r.driver?.user?.phone ?? null,
        entityAvatar: r.driver?.avatar ?? r.driver?.user?.avatar ?? null,
        orderId: r.orderId ?? null,
        orderNumber: r.order?.orderNumber ?? null,
        branchName: null,
        branchNameAr: null,
        actorName: null,
        description: r.note ?? r.description ?? null,
        isManualAdjustment: Boolean(r.isManualAdjustment),
        referenceId: r.referenceId ?? null,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    for (const r of vendorRows as any[]) {
      const storeName =
        r.vendor?.storeName || r.vendor?.storeNameAr || 'Vendor';
      const storeNameAr =
        r.vendor?.storeNameAr || r.vendor?.storeName || 'متجر';
      const dateObj = r.createdAt ? new Date(r.createdAt) : new Date(0);
      const txType = String(r.type ?? '');
      entries.push({
        id: `vendor:${r.id}`,
        source: 'VENDOR',
        type: txType,
        amount: Number(r.amount ?? 0),
        balanceAfter: Number(r.balanceAfter ?? 0),
        entityId: r.vendorId,
        entityName: storeName,
        entityNameAr: storeNameAr,
        entityPhone: r.vendor?.phone ?? null,
        entityAvatar: r.vendor?.logo ?? null,
        orderId: r.orderId ?? null,
        orderNumber: r.order?.orderNumber ?? null,
        branchName: r.fulfillment?.vendorBranch?.name ?? null,
        branchNameAr: r.fulfillment?.vendorBranch?.nameAr ?? null,
        actorName: null,
        description: r.description ?? null,
        isManualAdjustment:
          txType === VendorTransactionType.PAYOUT ||
          txType === VendorTransactionType.ADJUSTMENT ||
          txType === VendorTransactionType.REFUND,
        referenceId: r.referenceId ?? null,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    for (const r of managerRows as any[]) {
      const name = r.manager?.user?.name || 'Driver Manager';
      const dateObj = r.createdAt ? new Date(r.createdAt) : new Date(0);
      const txType = String(r.type ?? '');
      entries.push({
        id: `manager:${r.id}`,
        source: 'DRIVER_MANAGER',
        type: txType,
        amount: Number(r.amount ?? 0),
        balanceAfter: Number(r.balanceAfter ?? 0),
        entityId: r.managerId,
        entityName: name,
        entityNameAr: name,
        entityPhone: r.manager?.user?.phone ?? null,
        entityAvatar: r.manager?.user?.avatar ?? null,
        orderId: r.orderId ?? null,
        orderNumber: r.order?.orderNumber ?? null,
        branchName: null,
        branchNameAr: null,
        actorName: r.processedBy?.name ?? null,
        description: r.description ?? null,
        isManualAdjustment: txType === 'PAYOUT' || txType === 'ADJUSTMENT',
        referenceId: r.referenceId ?? null,
        createdAt: dateObj.toISOString(),
        timestampMs: dateObj.getTime(),
      });
    }

    let filtered = entries;

    if (typeFilter.length > 0 && typeFilter !== 'ALL') {
      filtered = filtered.filter((e) => e.type.toUpperCase() === typeFilter);
    }

    if (search.length > 0) {
      filtered = filtered.filter((e) => {
        const haystack = [
          e.entityName,
          e.entityNameAr,
          e.entityPhone,
          e.orderNumber,
          e.branchName,
          e.branchNameAr,
          e.actorName,
          e.description,
          e.referenceId,
          e.type,
        ]
          .filter(Boolean)
          .join(' ')
          .toLowerCase();
        return haystack.includes(search);
      });
    }

    filtered.sort(
      (a, b) => b.timestampMs - a.timestampMs || b.id.localeCompare(a.id),
    );

    let totalInflow = 0;
    let totalOutflow = 0;
    let driverCount = 0;
    let vendorCount = 0;
    let managerCount = 0;

    for (const e of filtered) {
      if (e.amount > 0) {
        totalInflow += e.amount;
      } else if (e.amount < 0) {
        totalOutflow += Math.abs(e.amount);
      }
      if (e.source === 'DRIVER') driverCount++;
      else if (e.source === 'VENDOR') vendorCount++;
      else if (e.source === 'DRIVER_MANAGER') managerCount++;
    }

    const total = filtered.length;
    const totalPages = Math.max(1, Math.ceil(total / limit));
    const startIdx = (page - 1) * limit;
    const items = filtered
      .slice(startIdx, startIdx + limit)
      .map(({ timestampMs: _ts, ...rest }) => rest);

    return {
      items,
      total,
      page,
      limit,
      totalPages,
      hasMore: page < totalPages,
      summary: {
        totalCount: total,
        totalInflow,
        totalOutflow,
        netAmount: totalInflow - totalOutflow,
        driverCount,
        vendorCount,
        managerCount,
      },
    };
  }

  private normalizeVendorType(type: string) {
    const map: Record<string, string> = {
      TOP_UP: 'ADJUSTMENT',
      PENALTY: 'ADJUSTMENT',
      CASH_COLLECTION: 'CASH_COLLECTED',
    };
    return map[type] ?? type;
  }
}
