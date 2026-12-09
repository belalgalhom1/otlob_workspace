import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import type { EventEmitter2 } from '@nestjs/event-emitter';
import {
  DriverShiftStatus,
  DriverStatus,
  Role,
  SwapRequestStatus,
} from '@prisma/client';
import type { Queue } from 'bullmq';
import { DriverErrors } from 'src/common/constants/response.constants';
import {
  DriverStatusChangedEvent,
  ShiftDisabledEvent,
  ShiftSwapAcceptedEvent,
} from 'src/common/events';
import { EVENTS } from 'src/common/events/event-names';
import type { JwtAccessPayload } from 'src/common/interfaces/jwt-payload.interface';
import { ShiftListener } from 'src/common/listeners/shift.listener';
import type { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import type { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { EVENT_JOBS } from 'src/infrastructure/queue/queues.constants';
import { DriverShiftsService } from './driver-shifts.service';
import { DriverShiftSwapWaitlistService } from './driver-shift-swap-waitlist.service';

interface MockNotifyJobPayload {
  dto: {
    userId: string;
    title: string;
    titleAr: string;
    body: string;
    bodyAr: string;
    data: Record<string, unknown>;
  };
}

describe('DriverShiftsService.adminRemoveDriverBulk', () => {
  const adminActor: JwtAccessPayload = {
    sub: 'admin-user-1',
    sid: 'sid-admin',
    role: Role.ADMIN,
    verified: true,
  };

  const managerActor: JwtAccessPayload = {
    sub: 'mgr-user-1',
    sid: 'sid-mgr',
    role: Role.DRIVER_MANAGER,
    verified: true,
  };

  function createService(overrides?: {
    driver?: { id: string; userId: string } | null;
    txDriver?: { id: string; userId: string; status: DriverStatus } | null;
    pools?: { id: string }[];
    shifts?: {
      id: string;
      shiftPoolId: string | null;
      status: DriverShiftStatus;
    }[];
    manager?: { id: string; manageAllDrivers: boolean } | null;
    assignment?: { id: string } | null;
  }) {
    const tx = {
      $executeRaw: jest.fn().mockResolvedValue(1),
      shiftPool: {
        findMany: jest
          .fn()
          .mockResolvedValue(overrides?.pools ?? [{ id: 'p1' }, { id: 'p2' }]),
      },
      driver: {
        findUnique: jest.fn().mockResolvedValue(
          overrides && 'txDriver' in overrides
            ? overrides.txDriver
            : {
                id: 'drv-1',
                userId: 'u-drv-1',
                status: DriverStatus.OFFLINE,
              },
        ),
        update: jest.fn().mockResolvedValue({}),
      },
      driverShift: {
        findMany: jest.fn().mockResolvedValue(overrides?.shifts ?? []),
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
      shiftSwapRequest: {
        updateMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
    };

    const prisma = {
      driver: {
        findUnique: jest
          .fn()
          .mockResolvedValue(
            overrides && 'driver' in overrides
              ? overrides.driver
              : { id: 'drv-1', userId: 'u-drv-1' },
          ),
      },
      driverManager: {
        findUnique: jest.fn().mockResolvedValue(overrides?.manager ?? null),
      },
      driverManagerAssignment: {
        findUnique: jest.fn().mockResolvedValue(overrides?.assignment ?? null),
      },
      $transaction: jest.fn((fn: (client: typeof tx) => Promise<unknown>) =>
        fn(tx),
      ),
    };

    const eventEmitter = {
      emit: jest.fn<boolean, [string, unknown]>(),
    };

    const service = new DriverShiftsService(
      prisma as unknown as PrismaService,
      { getSettings: jest.fn() } as unknown as PlatformSettingsService,
      eventEmitter as unknown as EventEmitter2,
    );
    const promoteSpy = jest
      .spyOn(service, 'promoteFromWaitlist')
      .mockResolvedValue(undefined);

    return { service, prisma, tx, eventEmitter, promoteSpy };
  }

  it('removes scheduled and cancelled shifts, cancels pending swaps, emits one bulk ShiftDisabledEvent, and promotes waitlists', async () => {
    const { service, tx, eventEmitter, promoteSpy } = createService({
      pools: [{ id: 'p1' }, { id: 'p2' }, { id: 'p3' }],
      shifts: [
        { id: 's1', shiftPoolId: 'p1', status: DriverShiftStatus.SCHEDULED },
        { id: 's2', shiftPoolId: 'p2', status: DriverShiftStatus.CANCELLED },
        { id: 's3', shiftPoolId: 'p3', status: DriverShiftStatus.COMPLETED },
      ],
    });

    const res = await service.adminRemoveDriverBulk(
      { driverId: 'drv-1', shiftPoolIds: ['p1', 'p2', 'p3'] },
      adminActor,
    );

    expect(res).toEqual({ success: true, removed: 2, skippedHistorical: 1 });
    expect(tx.shiftSwapRequest.updateMany).toHaveBeenCalledWith({
      where: {
        driverShiftId: { in: ['s1', 's2'] },
        status: SwapRequestStatus.PENDING,
      },
      data: { status: SwapRequestStatus.CANCELLED },
    });
    expect(tx.driverShift.deleteMany).toHaveBeenCalledWith({
      where: { id: { in: ['s1', 's2'] } },
    });
    expect(tx.driver.update).not.toHaveBeenCalled();
    expect(eventEmitter.emit).toHaveBeenCalledTimes(1);
    expect(eventEmitter.emit).toHaveBeenCalledWith(
      EVENTS.SHIFT_DISABLED,
      expect.objectContaining<Partial<ShiftDisabledEvent>>({
        driverUserId: 'u-drv-1',
        shiftId: 's1',
        reason: 'admin',
        count: 2,
      }),
    );
    expect(promoteSpy).toHaveBeenCalledTimes(2);
    expect(promoteSpy).toHaveBeenCalledWith('p1');
    expect(promoteSpy).toHaveBeenCalledWith('p2');
  });

  it('sets driver OFFLINE and emits DRIVER_STATUS_CHANGED when removing an ACTIVE shift and driver is ONLINE', async () => {
    const { service, tx, eventEmitter, promoteSpy } = createService({
      pools: [{ id: 'p1' }, { id: 'p2' }],
      txDriver: { id: 'drv-1', userId: 'u-drv-1', status: DriverStatus.ONLINE },
      shifts: [
        { id: 's1', shiftPoolId: 'p1', status: DriverShiftStatus.ACTIVE },
        { id: 's2', shiftPoolId: 'p2', status: DriverShiftStatus.SCHEDULED },
      ],
    });

    const res = await service.adminRemoveDriverBulk(
      { driverId: 'drv-1', shiftPoolIds: ['p1', 'p2'] },
      adminActor,
    );

    expect(res).toEqual({ success: true, removed: 2, skippedHistorical: 0 });
    expect(tx.driver.update).toHaveBeenCalledWith({
      where: { id: 'drv-1' },
      data: { status: DriverStatus.OFFLINE },
    });
    expect(eventEmitter.emit).toHaveBeenCalledWith(
      EVENTS.DRIVER_STATUS_CHANGED,
      expect.objectContaining<Partial<DriverStatusChangedEvent>>({
        driverId: 'drv-1',
        driverUserId: 'u-drv-1',
        oldStatus: DriverStatus.ONLINE,
        newStatus: DriverStatus.OFFLINE,
      }),
    );
    expect(eventEmitter.emit).toHaveBeenCalledWith(
      EVENTS.SHIFT_DISABLED,
      expect.any(ShiftDisabledEvent),
    );
    expect(promoteSpy).toHaveBeenCalledTimes(2);
  });

  it('rejects atomically without deleting any shift when driver is ON_DELIVERY on an ACTIVE shift', async () => {
    const { service, tx, eventEmitter, promoteSpy } = createService({
      pools: [{ id: 'p1' }, { id: 'p2' }],
      txDriver: {
        id: 'drv-1',
        userId: 'u-drv-1',
        status: DriverStatus.ON_DELIVERY,
      },
      shifts: [
        { id: 's1', shiftPoolId: 'p1', status: DriverShiftStatus.ACTIVE },
        { id: 's2', shiftPoolId: 'p2', status: DriverShiftStatus.SCHEDULED },
      ],
    });

    await expect(
      service.adminRemoveDriverBulk(
        { driverId: 'drv-1', shiftPoolIds: ['p1', 'p2'] },
        adminActor,
      ),
    ).rejects.toThrow(
      new BadRequestException(DriverErrors.CANNOT_END_WHILE_ON_DELIVERY),
    );

    expect(tx.driver.update).not.toHaveBeenCalled();
    expect(tx.shiftSwapRequest.updateMany).not.toHaveBeenCalled();
    expect(tx.driverShift.deleteMany).not.toHaveBeenCalled();
    expect(eventEmitter.emit).not.toHaveBeenCalled();
    expect(promoteSpy).not.toHaveBeenCalled();
  });

  it('preserves historical-only shifts without emitting notifications or waitlist promotion', async () => {
    const { service, tx, eventEmitter, promoteSpy } = createService({
      pools: [{ id: 'p1' }, { id: 'p2' }],
      shifts: [
        { id: 's1', shiftPoolId: 'p1', status: DriverShiftStatus.COMPLETED },
        { id: 's2', shiftPoolId: 'p2', status: DriverShiftStatus.MISSED },
      ],
    });

    const res = await service.adminRemoveDriverBulk(
      { driverId: 'drv-1', shiftPoolIds: ['p1', 'p2'] },
      adminActor,
    );

    expect(res).toEqual({ success: true, removed: 0, skippedHistorical: 2 });
    expect(tx.driverShift.deleteMany).not.toHaveBeenCalled();
    expect(eventEmitter.emit).not.toHaveBeenCalled();
    expect(promoteSpy).not.toHaveBeenCalled();
  });

  it('rejects duplicate shiftPoolIds', async () => {
    const { service, prisma } = createService();

    await expect(
      service.adminRemoveDriverBulk(
        { driverId: 'drv-1', shiftPoolIds: ['p1', 'p1'] },
        adminActor,
      ),
    ).rejects.toThrow(
      new BadRequestException(DriverErrors.SHIFT_POOL_IDS_MUST_BE_UNIQUE),
    );

    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it('throws NotFoundException when driver does not exist', async () => {
    const { service } = createService({ driver: null });

    await expect(
      service.adminRemoveDriverBulk(
        { driverId: 'missing-drv', shiftPoolIds: ['p1'] },
        adminActor,
      ),
    ).rejects.toThrow(new NotFoundException(DriverErrors.PROFILE_NOT_FOUND));
  });

  it('throws NotFoundException when one or more shift pools are missing', async () => {
    const { service } = createService({ pools: [{ id: 'p1' }] });

    await expect(
      service.adminRemoveDriverBulk(
        { driverId: 'drv-1', shiftPoolIds: ['p1', 'p2'] },
        adminActor,
      ),
    ).rejects.toThrow(new NotFoundException(DriverErrors.SHIFT_POOL_MISSING));
  });

  it('enforces DRIVER_MANAGER scope for unassigned drivers', async () => {
    const { service } = createService({
      manager: { id: 'mgr-1', manageAllDrivers: false },
      assignment: null,
    });

    await expect(
      service.adminRemoveDriverBulk(
        { driverId: 'drv-1', shiftPoolIds: ['p1'] },
        managerActor,
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('allows DRIVER_MANAGER when assigned to the driver', async () => {
    const { service } = createService({
      manager: { id: 'mgr-1', manageAllDrivers: false },
      assignment: { id: 'assign-1' },
      pools: [{ id: 'p1' }],
      shifts: [
        { id: 's1', shiftPoolId: 'p1', status: DriverShiftStatus.SCHEDULED },
      ],
    });

    const res = await service.adminRemoveDriverBulk(
      { driverId: 'drv-1', shiftPoolIds: ['p1'] },
      managerActor,
    );

    expect(res).toEqual({ success: true, removed: 1, skippedHistorical: 0 });
  });

  it('removeDriverFromShift blocks deleting an ACTIVE shift while driver is ON_DELIVERY and preserves SUSPENDED status', async () => {
    const deleteShift = jest.fn();
    const updateDriver = jest.fn();
    const prisma: any = {
      driverShift: {
        findUnique: jest
          .fn()
          .mockResolvedValueOnce({
            id: 'sh-deliv',
            driverId: 'drv-1',
            shiftPoolId: 'p1',
            status: DriverShiftStatus.ACTIVE,
            driver: {
              id: 'drv-1',
              status: DriverStatus.ON_DELIVERY,
              user: { id: 'u-drv-1' },
            },
            swapRequests: [],
          })
          .mockResolvedValueOnce({
            id: 'sh-susp',
            driverId: 'drv-1',
            shiftPoolId: null,
            status: DriverShiftStatus.ACTIVE,
            driver: {
              id: 'drv-1',
              status: DriverStatus.SUSPENDED,
              user: { id: 'u-drv-1' },
            },
            swapRequests: [],
          }),
        delete: deleteShift,
      },
      driver: {
        update: updateDriver,
      },
    };

    const service = new DriverShiftsService(
      prisma as unknown as PrismaService,
      { getSettings: jest.fn() } as unknown as PlatformSettingsService,
      { emit: jest.fn() } as unknown as EventEmitter2,
    );

    await expect(
      service.removeDriverFromShift('sh-deliv', adminActor),
    ).rejects.toThrow(
      new BadRequestException(DriverErrors.CANNOT_END_WHILE_ON_DELIVERY),
    );
    expect(deleteShift).not.toHaveBeenCalled();

    const res = await service.removeDriverFromShift('sh-susp', adminActor);
    expect(res).toEqual({ success: true, removed: 1 });
    expect(updateDriver).not.toHaveBeenCalled();
    expect(deleteShift).toHaveBeenCalledWith({ where: { id: 'sh-susp' } });
  });

  it('offerSwap reopens a previously ACCEPTED or CANCELLED swap request on the same shift without P2002 collision', async () => {
    const updateSwap = jest.fn().mockResolvedValue({
      id: 'swap-prev',
      driverShiftId: 'sh-1',
      offeredByDriverId: 'drv-2',
      status: SwapRequestStatus.PENDING,
    });
    const createSwap = jest.fn();
    const prisma: any = {
      driver: {
        findUnique: jest.fn().mockResolvedValue({ id: 'drv-2' }),
      },
      driverShift: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'sh-1',
          driverId: 'drv-2',
          status: DriverShiftStatus.SCHEDULED,
          startTime: new Date(Date.now() + 2 * 60 * 60 * 1000),
        }),
      },
      shiftSwapRequest: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'swap-prev',
          driverShiftId: 'sh-1',
          status: SwapRequestStatus.ACCEPTED,
        }),
        update: updateSwap,
        create: createSwap,
      },
    };

    const service = new DriverShiftsService(
      prisma as unknown as PrismaService,
      {
        getSettings: jest
          .fn()
          .mockResolvedValue({ driverShiftsEnabled: true }),
      } as unknown as PlatformSettingsService,
      { emit: jest.fn() } as unknown as EventEmitter2,
    );

    const reopened = await service.offerSwap('u-drv-2', 'sh-1');
    expect(reopened.status).toBe(SwapRequestStatus.PENDING);
    expect(updateSwap).toHaveBeenCalledWith({
      where: { id: 'swap-prev' },
      data: {
        offeredByDriverId: 'drv-2',
        status: SwapRequestStatus.PENDING,
      },
    });
    expect(createSwap).not.toHaveBeenCalled();
  });
});

describe('ShiftListener.handleShiftDisabled', () => {
  it('enqueues bulk notification copy when count > 1', async () => {
    const addMock = jest
      .fn<Promise<unknown>, [string, MockNotifyJobPayload]>()
      .mockResolvedValue({});
    const listener = new ShiftListener({
      add: addMock,
    } as unknown as Queue);

    await listener.handleShiftDisabled(
      new ShiftDisabledEvent('u-drv-1', 's1', 'admin', 5),
    );

    expect(addMock).toHaveBeenCalledTimes(1);
    const [jobName, payload] = addMock.mock.calls[0];
    expect(jobName).toBe(EVENT_JOBS.NOTIFY);
    expect(payload.dto.userId).toBe('u-drv-1');
    expect(payload.dto.title).toBe('Shifts Removed');
    expect(payload.dto.body).toContain(
      '5 shifts assigned to you were removed by admin.',
    );
    expect(payload.dto.bodyAr).toContain('من قبل الإدارة');
    expect(payload.dto.data).toEqual({
      shiftId: 's1',
      type: 'SHIFT_REMOVED',
      count: 5,
    });
  });

  it('keeps singular notification copy when count is 1 and ignores self reason', async () => {
    const addMock = jest
      .fn<Promise<unknown>, [string, MockNotifyJobPayload]>()
      .mockResolvedValue({});
    const listener = new ShiftListener({
      add: addMock,
    } as unknown as Queue);

    await listener.handleShiftDisabled(
      new ShiftDisabledEvent('u-drv-1', 's1', 'self', 3),
    );
    expect(addMock).not.toHaveBeenCalled();

    await listener.handleShiftDisabled(
      new ShiftDisabledEvent('u-drv-1', 's1', 'admin', 1),
    );
    expect(addMock).toHaveBeenCalledTimes(1);
    const [jobName, payload] = addMock.mock.calls[0];
    expect(jobName).toBe(EVENT_JOBS.NOTIFY);
    expect(payload.dto.title).toBe('Shift Removed');
    expect(payload.dto.body).toBe(
      'A shift assigned to you was removed by admin. Open the app to see your updated schedule.',
    );
    expect(payload.dto.bodyAr).toContain('من قبل الإدارة');
    expect(payload.dto.data).toEqual({
      shiftId: 's1',
      type: 'SHIFT_REMOVED',
    });
  });
});

describe('DriverShiftSwapWaitlistService.acceptSwap & ShiftListener.handleShiftSwapAccepted', () => {
  it('emits SHIFT_SWAP_ACCEPTED and enqueues localized SYSTEM shift notification to the offering driver', async () => {
    const emit = jest.fn();
    const tx = {
      $executeRaw: jest.fn().mockResolvedValue(1),
      shiftSwapRequest: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'swap-1',
          offeredByDriverId: 'drv-offer',
          driverShiftId: 'sh-1',
          status: SwapRequestStatus.PENDING,
          driverShift: {
            id: 'sh-1',
            shiftPoolId: 'pool-1',
            status: DriverShiftStatus.SCHEDULED,
            startTime: new Date(Date.now() + 2 * 60 * 60 * 1000),
            endTime: new Date(Date.now() + 6 * 60 * 60 * 1000),
            driver: {
              id: 'drv-offer',
              userId: 'u-offer',
              vehicleType: 'MOTORCYCLE',
            },
            zone: {
              name: 'Nasr City',
              nameAr: 'مدينة نصر',
            },
          },
        }),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      driverShift: {
        findFirst: jest.fn().mockResolvedValue(null),
        update: jest.fn().mockResolvedValue({
          id: 'sh-1',
          driverId: 'drv-accept',
          startTime: new Date('2026-12-10T10:00:00.000Z'),
        }),
      },
      shiftPoolWaitlist: {
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
    };
    const prisma = {
      driver: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'drv-accept',
          userId: 'u-accept',
          name: 'Karim',
          vehicleType: 'MOTORCYCLE',
          isApproved: true,
          status: DriverStatus.OFFLINE,
        }),
      },
      $transaction: jest.fn(async (fn: (client: typeof tx) => unknown) =>
        fn(tx),
      ),
    };

    const waitlistService = new DriverShiftSwapWaitlistService(
      prisma as unknown as PrismaService,
      {
        getSettings: jest
          .fn()
          .mockResolvedValue({ driverShiftsEnabled: true }),
      } as unknown as PlatformSettingsService,
      { emit } as unknown as EventEmitter2,
    );

    const updatedShift = await waitlistService.acceptSwap('u-accept', 'swap-1');
    expect(updatedShift.driverId).toBe('drv-accept');
    expect(emit).toHaveBeenCalledWith(
      EVENTS.SHIFT_SWAP_ACCEPTED,
      expect.objectContaining({
        offeringDriverUserId: 'u-offer',
        shiftId: 'sh-1',
        acceptedByDriverName: 'Karim',
        zoneName: 'Nasr City',
        zoneNameAr: 'مدينة نصر',
      }),
    );

    const event = emit.mock.calls[0][1] as ShiftSwapAcceptedEvent;
    const addMock = jest
      .fn<Promise<unknown>, [string, MockNotifyJobPayload]>()
      .mockResolvedValue({});
    const listener = new ShiftListener({
      add: addMock,
    } as unknown as Queue);

    await listener.handleShiftSwapAccepted(event);
    expect(addMock).toHaveBeenCalledTimes(1);
    const [jobName, payload] = addMock.mock.calls[0];
    expect(jobName).toBe(EVENT_JOBS.NOTIFY);
    expect(payload.dto.userId).toBe('u-offer');
    expect(payload.dto.title).toBe('Shift Swap Accepted');
    expect(payload.dto.body).toContain('Karim accepted your shift swap');
    expect(payload.dto.body).toContain('Nasr City');
    expect(payload.dto.bodyAr).toContain('مدينة نصر');
    expect(payload.dto.data).toEqual({
      shiftId: 'sh-1',
      type: 'SHIFT_SWAP_ACCEPTED',
      route: '/shifts',
    });
  });
});
