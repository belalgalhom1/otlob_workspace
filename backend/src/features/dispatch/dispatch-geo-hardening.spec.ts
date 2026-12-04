import {
  DeliveryGroupStatus,
  DriverAssistRequestStatus,
  DriverShiftStatus,
  DriverStatus,
  OrderStatus,
  OrderType,
  Role,
  VehicleType,
} from '@prisma/client';
import { OrderErrors } from '../../common/constants/response.constants';
import { createHash } from 'crypto';
import {
  DriverLocationUpdatedEvent,
  DriverStatusChangedEvent,
  OrderStatusChangedEvent,
} from '../../common/events';
import { enqueueDispatchWaveSafely } from '../../common/orders/dispatch-wave.helper';
import { EVENTS } from '../../common/events/event-names';
import { WS_EVENTS } from '../../common/events/ws-events';
import { applyPrecisionReduction } from '../../common/geo/geo.utils';
import { DriverListener } from '../../common/listeners/driver.listener';
import { SocketListener } from '../../common/listeners/socket.listener';
import { ORDER_JOBS } from '../../infrastructure/queue/queues.constants';
import { SocketAuthService } from '../../infrastructure/socket/socket-auth.service';
import { DriverAssistMatchingService } from '../drivers/driver-assist-matching.service';
import { DriverAdminService } from '../drivers/driver-admin.service';
import { DriversService } from '../drivers/drivers.service';
import { OrderEventsHandler } from '../events/order-events.handler';
import { DriverTrackingService } from '../location/driver-tracking.service';
import {
  DRIVER_GEO_POOL_KEY,
  LocationRepository,
} from '../location/location.repository';
import { OrderGeoRepository } from '../orders/repositories/order-geo.repository';
import { OrderSearchService } from '../orders/order-search.service';
import { OrdersStateService } from '../orders/orders-state.service';
import { DispatchLifecycleService } from './dispatch-lifecycle.service';
import { DispatchSearchTracker } from './dispatch-search-tracker.service';
import { DriverSearchPhase } from './dispatch-search.types';
import { DispatchProcessor } from './dispatch.processor';
import { DispatchService } from './dispatch.service';

describe('Dispatch & Geo-Search Security, Concurrency & Performance Hardening', () => {
  it('masks live driver GPS coordinates streamed to customers while preserving exact coords for admin driver rooms', async () => {
    const rawLng = 31.2357123;
    const rawLat = 30.0444123;
    const emittedEvents: DriverLocationUpdatedEvent[] = [];
    const redis = {
      get: jest
        .fn()
        .mockResolvedValueOnce('drv-1')
        .mockResolvedValueOnce(
          JSON.stringify({
            orders: [{ orderId: 'ord-1', customerUserId: 'cust-u-1' }],
          }),
        ),
      geoadd: jest.fn().mockResolvedValue(1),
      set: jest.fn().mockResolvedValue(undefined),
    };
    const tracking = new DriverTrackingService(
      new LocationRepository({} as any, redis as any),
      {
        getSettings: jest.fn().mockResolvedValue({
          driverLocationFreshnessTtlSecs: 90,
          driverLocationPrecisionMeters: 300,
        }),
      } as any,
      {
        emit: jest.fn((_, ev) => emittedEvents.push(ev)),
      } as any,
    );

    await tracking.processLiveLocationUpdate('drv-u-1', rawLng, rawLat);
    expect(emittedEvents).toHaveLength(1);

    const emitToUser = jest.fn().mockResolvedValue(undefined);
    const emitToRoom = jest.fn().mockResolvedValue(undefined);
    const socketListener = new SocketListener(tracking, {
      emitToUser,
      emitToRoom,
    } as any);
    socketListener.handleLocationUpdated(emittedEvents[0]);

    const expectedMasked = applyPrecisionReduction(rawLng, rawLat, 300);
    expect(emitToUser).toHaveBeenCalledWith(
      'cust-u-1',
      WS_EVENTS.DRIVER_LOCATION,
      expect.objectContaining({
        orderId: 'ord-1',
        longitude: expectedMasked.lng,
        latitude: expectedMasked.lat,
      }),
    );
    expect(emitToRoom).toHaveBeenCalledWith(
      'driver_drv-1',
      WS_EVENTS.DRIVER_LOCATION,
      expect.objectContaining({
        longitude: rawLng,
        latitude: rawLat,
      }),
    );
  });

  it('blocks soft-deleted/unapproved drivers at WS auth, prevents OFFLINE/ON_BREAK geo-pool poisoning, and evicts on status change', async () => {
    const driverFindUnique = jest
      .fn()
      .mockResolvedValueOnce({
        id: 'drv-del',
        status: DriverStatus.OFFLINE,
        deletedAt: new Date(),
        isApproved: true,
      })
      .mockResolvedValueOnce({
        id: 'drv-unapproved',
        status: DriverStatus.OFFLINE,
        deletedAt: null,
        isApproved: false,
      })
      .mockResolvedValueOnce({
        id: 'drv-ok',
        status: DriverStatus.ONLINE,
        deletedAt: null,
        isApproved: true,
      });

    const socketAuth = new SocketAuthService({
      driver: { findUnique: driverFindUnique },
    } as any);

    await expect(
      socketAuth.authorize('u-del', Role.DRIVER),
    ).resolves.toBe(false);
    await expect(
      socketAuth.authorize('u-unapproved', Role.DRIVER),
    ).resolves.toBe(false);
    await expect(
      socketAuth.authorize('u-ok', Role.DRIVER),
    ).resolves.toBe(true);

    // Offline driver sending location ping must NOT be inserted into geo pool
    const redis = {
      get: jest.fn().mockResolvedValue(null),
      geoadd: jest.fn(),
      set: jest.fn(),
      del: jest.fn().mockResolvedValue(undefined),
      zrem: jest.fn().mockResolvedValue(undefined),
    };
    const repo = new LocationRepository(
      {
        driver: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'drv-off',
            status: DriverStatus.OFFLINE,
            isApproved: true,
            deletedAt: null,
          }),
        },
      } as any,
      redis as any,
    );
    const tracking = new DriverTrackingService(
      repo,
      { getSettings: jest.fn().mockResolvedValue({}) } as any,
      { emit: jest.fn() } as any,
    );

    await tracking.processLiveLocationUpdate('u-off', 31.2, 30.0);
    expect(redis.geoadd).not.toHaveBeenCalled();
    expect(redis.zrem).toHaveBeenCalledWith(DRIVER_GEO_POOL_KEY, 'drv-off');

    // Transition to ON_BREAK evicts geo presence + cached user-driver map
    const driverListener = new DriverListener(
      { emitToUser: jest.fn().mockResolvedValue(undefined), disconnectUser: jest.fn() } as any,
      { add: jest.fn() } as any,
      undefined,
      tracking,
    );
    await driverListener.handleStatusChanged(
      new DriverStatusChangedEvent(
        'drv-1',
        'u-drv-1',
        DriverStatus.ONLINE,
        DriverStatus.ON_BREAK,
      ),
    );
    expect(redis.zrem).toHaveBeenCalledWith(DRIVER_GEO_POOL_KEY, 'drv-1');
    expect(redis.del).toHaveBeenCalledWith('otlobegy:user-driver-map:u-drv-1');
  });

  it('enforces active shift requirement inside commitAcceptanceTransaction when shifts are enabled mid-wave', async () => {
    const expiresAt = new Date(Date.now() + 30_000).toISOString();
    const makeAcceptanceHarness = (activeShift: { id: string } | null) => {
      const tx: any = {
        $queryRaw: jest.fn().mockResolvedValue([{ id: 'locked' }]),
        order: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ status: OrderStatus.LOOKING_FOR_DRIVER }),
          update: jest.fn().mockResolvedValue({ revision: 3 }),
        },
        driver: {
          findUnique: jest.fn().mockResolvedValue({
            tier: 'GOLD',
            vehicleType: VehicleType.MOTORCYCLE,
            isApproved: true,
            deletedAt: null,
            hasUnpaidCommission: false,
          }),
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        driverShift: {
          findFirst: jest.fn().mockResolvedValue(activeShift),
          findUnique: jest.fn(),
        },
        orderDispatch: {
          create: jest.fn().mockResolvedValue({}),
          createMany: jest.fn().mockResolvedValue({ count: 0 }),
        },
        orderDeliveryGroup: {
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        orderStatusEvent: {
          upsert: jest.fn().mockResolvedValue({}),
          create: jest.fn().mockResolvedValue({}),
        },
      };

      const prisma: any = {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'ord-1',
            orderNumber: 'OTL-100',
            type: OrderType.STANDARD,
            requestedVehicleType: null,
            status: OrderStatus.LOOKING_FOR_DRIVER,
            paymentMethod: 'CASH',
            paymentStatus: 'PENDING',
            upfrontAmount: 0,
            customerId: 'cust-1',
            distanceKm: 3,
            customer: { userId: 'u-cust-1' },
            vendorFulfillments: [],
            deliveryGroups: [
              {
                id: 'grp-1',
                status: DeliveryGroupStatus.LOOKING_FOR_DRIVER,
                primaryDriverId: null,
              },
            ],
          }),
        },
        orderVendorFulfillment: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        $transaction: jest.fn((fn: any) => fn(tx)),
      };

      const dispatchRepo: any = {
        getBroadcast: jest.fn().mockResolvedValue({
          dispatchId: 'disp-1',
          orderId: 'ord-1',
          deliveryGroupId: 'grp-1',
          type: OrderType.STANDARD,
          candidates: [
            {
              driverId: 'drv-1',
              userId: 'u-drv-1',
              driverShiftId: null, // Broadcast before shifts were toggled ON
              deliveryGroupId: 'grp-1',
              distanceKm: 1.2,
              estimatedEarnings: 25,
              isStacked: false,
            },
          ],
          expiresAt,
        }),
        getRejectedDriverIds: jest.fn().mockResolvedValue([]),
        deleteBroadcast: jest.fn().mockResolvedValue(undefined),
        releaseActiveClaim: jest.fn().mockResolvedValue(true),
        deleteDispatchState: jest.fn().mockResolvedValue(undefined),
        deleteRejectedSet: jest.fn().mockResolvedValue(undefined),
        removeDispatchForCandidates: jest.fn().mockResolvedValue(undefined),
        createTerminalRecords: jest.fn().mockResolvedValue(undefined),
      };

      const lifecycle = new DispatchLifecycleService(
        dispatchRepo,
        {
          getSettings: jest.fn().mockResolvedValue({
            driverShiftsEnabled: true,
            allowMotorcycle: true,
            maxActiveOrdersPerDriver: 1,
          }),
        } as any,
        { emit: jest.fn() } as any,
        prisma,
        {
          getOrderLocationContext: jest.fn().mockResolvedValue({
            requestedVehicleType: null,
            lng: 31.23,
            lat: 30.04,
            deliveryLng: 31.25,
            deliveryLat: 30.06,
          }),
          getDeliveryGroupPickupLocation: jest
            .fn()
            .mockResolvedValue({ lng: 31.23, lat: 30.04 }),
          getDistanceKm: jest.fn().mockResolvedValue(2.5),
        } as any,
        { add: jest.fn() } as any,
        { add: jest.fn().mockResolvedValue(undefined) } as any,
        {
          record: jest.fn().mockResolvedValue(undefined),
          markProcessed: jest.fn().mockResolvedValue(undefined),
        } as any,
        { onOrderStatusChanged: jest.fn().mockResolvedValue(undefined) } as any,
        { countActiveUnits: jest.fn().mockResolvedValue(0) } as any,
      );

      return { lifecycle, tx };
    };

    // No active shift -> blocked
    const blocked = makeAcceptanceHarness(null);
    await expect(
      blocked.lifecycle.handleAcceptance('disp-1', 'drv-1'),
    ).rejects.toThrow(OrderErrors.DRIVER_ALREADY_ON_ORDER);

    // Active shift exists -> allowed and bound onto primaryDriverShiftId
    const allowed = makeAcceptanceHarness({ id: 'shift-live-1' });
    await expect(
      allowed.lifecycle.handleAcceptance('disp-1', 'drv-1'),
    ).resolves.toBe(true);
    expect(allowed.tx.orderDeliveryGroup.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          primaryDriverId: 'drv-1',
          primaryDriverShiftId: 'shift-live-1',
        }),
      }),
    );
  });

  it('persists dispatchState and uses deterministic jobId on no_drivers wave retry while preventing multi-group status regression', async () => {
    const saveDispatchState = jest.fn().mockResolvedValue(undefined);
    const queueAdd = jest.fn().mockResolvedValue(undefined);

    let savedSnapshot: any = {
      orderId: 'ord-mv-1',
      orderNumber: 'OTL-MV-1',
      orderType: OrderType.STANDARD,
      customerUserId: 'cust-u-1',
      orderStatus: OrderStatus.PICKED_UP,
      revision: 5,
      phase: DriverSearchPhase.DRIVER_FOUND,
      attempt: 1,
      maxAttempts: 5,
      radiusKm: 3,
      maxRadiusKm: 15,
      contactedCount: 1,
      totalContactedDriverIds: ['drv-1'],
      rejectedDriverIds: [],
      waveExpiresAt: null,
      searchTimeoutSecs: 30,
      searchStartedAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
      terminalReason: 'NONE',
      sequence: 100,
    };

    const tracker = new DispatchSearchTracker(
      {
        getSearchSnapshot: jest.fn(async () => savedSnapshot),
        saveSearchSnapshot: jest.fn(async (_id, snap) => {
          savedSnapshot = snap;
        }),
      } as any,
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchMaxAttempts: 5,
          driverAcceptTimeoutSecs: 30,
        }),
      } as any,
    );

    const processor = new DispatchProcessor(
      {
        attemptDispatch: jest.fn().mockResolvedValue('no_drivers'),
      } as any,
      { saveDispatchState } as any,
      { transitionAcceptedOrderToSearching: jest.fn() } as any,
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchMaxAttempts: 5,
          driverAcceptTimeoutSecs: 30,
          driverSearchRadiusKm: 3,
          driverSearchRadiusStepKm: 3,
          driverSearchRadiusMaxKm: 15,
        }),
      } as any,
      {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'ord-mv-1',
            status: OrderStatus.LOOKING_FOR_DRIVER,
            createdAt: new Date(),
            updatedAt: new Date(),
          }),
        },
      } as any,
      {} as any,
      { add: queueAdd } as any,
      tracker,
    );

    await processor.process({
      id: 'job-1',
      name: ORDER_JOBS.DISPATCH,
      data: {
        orderId: 'ord-mv-1',
        orderNumber: 'OTL-MV-1',
        attempt: 1,
        excludeDriverIds: ['drv-prev'],
        deliveryGroupId: 'grp-2',
      },
    } as any);

    expect(saveDispatchState).toHaveBeenCalledWith(
      'grp-2',
      { attempt: 2, excludeDriverIds: ['drv-prev'] },
      1800,
    );
    expect(queueAdd).toHaveBeenCalledWith(
      ORDER_JOBS.DISPATCH,
      {
        orderId: 'ord-mv-1',
        orderNumber: 'OTL-MV-1',
        attempt: 2,
        excludeDriverIds: ['drv-prev'],
        deliveryGroupId: 'grp-2',
      },
      expect.objectContaining({
        delay: 30_000,
        jobId: 'dispatch-wave-grp-2-2',
        removeOnComplete: true,
      }),
    );
    // Sibling group's PICKED_UP parent status is NOT regressed back to LOOKING_FOR_DRIVER
    expect(savedSnapshot.orderStatus).toBe(OrderStatus.PICKED_UP);
  });

  it('excludes REJECTED/CANCELLED fulfillments in getDeliveryGroupPickupLocation, computes distance in memory, and uses O(1) Redis sets for assist offers', async () => {
    const queryRaw = jest.fn().mockResolvedValue([{ lng: 31.26, lat: 30.01 }]);
    const locRepo = new LocationRepository({ $queryRaw: queryRaw } as any, {} as any);

    // getDistanceKm runs purely in memory without touching Prisma
    const km = await locRepo.getDistanceKm(31.2357, 30.0444, 31.26, 29.96);
    expect(km).toBeGreaterThan(9);
    expect(queryRaw).not.toHaveBeenCalled();

    await locRepo.getDeliveryGroupPickupLocation('grp-mv');
    const sqlStrings = queryRaw.mock.calls[0][0] as readonly string[];
    expect(sqlStrings.join('?')).toContain(
      `f.status NOT IN ('REJECTED'::"OrderVendorFulfillmentStatus", 'CANCELLED'::"OrderVendorFulfillmentStatus")`,
    );

    // Assist offers use O(1) smembers + mget without calling scanKeys
    const scanKeys = jest.fn();
    const smembers = jest.fn().mockResolvedValue(['req-99']);
    const mget = jest.fn().mockResolvedValue([
      JSON.stringify({
        driverIds: ['drv-2'],
        orderId: 'ord-99',
        orderNumber: 'OTL-99',
        deliveryGroupId: 'grp-99',
        reason: 'Bulky order',
        proposedAssistFee: 30,
        expiresAt: new Date(Date.now() + 10_000).toISOString(),
      }),
    ]);
    const matching = new DriverAssistMatchingService(
      {
        driver: { findUnique: jest.fn().mockResolvedValue({ id: 'drv-2' }) },
        driverShift: { findMany: jest.fn() },
      } as any,
      { emit: jest.fn() } as any,
      {} as any,
      {} as any,
      {
        scanKeys,
        smembers,
        mget,
        sismember: jest.fn().mockResolvedValue(0),
        srem: jest.fn().mockResolvedValue(0),
      } as any,
    );

    const offers = await matching.getPendingAssistOffers({
      sub: 'u-drv-2',
      role: Role.DRIVER,
    } as any);
    expect(offers).toHaveLength(1);
    expect(offers[0].requestId).toBe('req-99');
    expect(scanKeys).not.toHaveBeenCalled();
  });

  it('enqueueDispatchWaveSafely removes stale failed/completed jobs while preserving active/delayed deduplication', async () => {
    const failedRemove = jest.fn().mockResolvedValue(undefined);
    const delayedRemove = jest.fn().mockResolvedValue(undefined);
    const add = jest.fn().mockResolvedValue(undefined);

    const queueWithFailed = {
      getJob: jest.fn().mockResolvedValue({
        getState: jest.fn().mockResolvedValue('failed'),
        remove: failedRemove,
      }),
      add,
    };
    await enqueueDispatchWaveSafely(
      queueWithFailed as any,
      { orderId: 'ord-1', attempt: 1 },
      { jobId: 'dispatch-wave-grp-1-1', removeOnComplete: true },
    );
    expect(failedRemove).toHaveBeenCalledTimes(1);
    expect(add).toHaveBeenCalledTimes(1);

    const queueWithDelayed = {
      getJob: jest.fn().mockResolvedValue({
        getState: jest.fn().mockResolvedValue('delayed'),
        remove: delayedRemove,
      }),
      add,
    };
    await enqueueDispatchWaveSafely(
      queueWithDelayed as any,
      { orderId: 'ord-1', attempt: 2 },
      { jobId: 'dispatch-wave-grp-1-2', removeOnComplete: true },
    );
    expect(delayedRemove).not.toHaveBeenCalled();
    expect(add).toHaveBeenCalledTimes(2);
  });

  it('masks nearby driver preview coordinates, HMAC-salts markerKey against UUID brute-forcing, and uses assigned group pickup on multi-group ETA', async () => {
    const rawLng = 31.2357123;
    const rawLat = 30.0444123;
    const expectedMasked = applyPrecisionReduction(rawLng, rawLat, 100);

    const geoSearch = {
      findNearbyDrivers: jest.fn().mockResolvedValue([
        {
          id: 'drv-secret-uuid',
          userId: 'u-drv-1',
          vehicleType: VehicleType.CAR,
          distanceKm: 0.9,
          activeShiftId: null,
        },
      ]),
    };
    const locationRepo = {
      getLiveDriverLocations: jest
        .fn()
        .mockResolvedValue(
          new Map([['drv-secret-uuid', { lng: rawLng, lat: rawLat, isFresh: true }]]),
        ),
      getOrderLocationContext: jest.fn().mockResolvedValue({
        lng: 31.2, // Group 1 store
        lat: 30.0,
        deliveryLng: 31.28,
        deliveryLat: 30.08,
      }),
      getDeliveryGroupPickupLocation: jest.fn().mockResolvedValue({
        lng: 31.25, // Group 2 store
        lat: 30.05,
      }),
      getDistanceKm: jest.fn().mockResolvedValue(0.42),
    };
    const driverTracking = {
      getDriverLocationWithState: jest
        .fn()
        .mockResolvedValue({ lng: 31.248, lat: 30.048, isLive: true }),
    };

    const searchService = new OrderSearchService(
      {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'ord-multi',
            orderNumber: 'OTL-MULTI',
            type: OrderType.STANDARD,
            status: OrderStatus.PREPARING,
            revision: 3,
            distanceKm: 5,
            requestedVehicleType: null,
            cancelReason: null,
            cancelledByRole: null,
            cancelledByUserId: null,
            createdAt: new Date(),
            updatedAt: new Date(),
            customer: { id: 'c-1', userId: 'u-cust-1' },
            deliveryGroups: [
              {
                id: 'grp-1',
                status: DeliveryGroupStatus.LOOKING_FOR_DRIVER,
                primaryDriverId: null,
                sequence: 1,
              },
              {
                id: 'grp-2',
                status: DeliveryGroupStatus.PREPARING,
                primaryDriverId: 'drv-grp-2',
                sequence: 2,
              },
            ],
          }),
        },
      } as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchRadiusKm: 3,
          driverSearchRadiusStepKm: 3,
          driverSearchRadiusMaxKm: 15,
          driverSearchMaxAttempts: 5,
          driverAcceptTimeoutSecs: 30,
          driverLocationPrecisionMeters: 100,
          allowCar: true,
          allowMotorcycle: true,
        }),
      } as any,
      geoSearch as any,
      driverTracking as any,
      locationRepo as any,
      { getSearchSnapshot: jest.fn().mockResolvedValue(null) } as any,
      {} as any,
      {} as any,
      { canManageOrders: jest.fn().mockResolvedValue(false) } as any,
      {} as any,
      {} as any,
      {} as any,
    );

    const preview = await searchService.getNearbyDriversPreview({
      lat: 30.04,
      lng: 31.24,
      type: OrderType.RIDE,
    });
    expect(preview.drivers).toHaveLength(1);
    expect(preview.drivers[0].latitude).toBe(expectedMasked.lat);
    expect(preview.drivers[0].longitude).toBe(expectedMasked.lng);

    const unsaltedSha = createHash('sha256')
      .update('preview:30.04:31.24:drv-secret-uuid')
      .digest('hex')
      .slice(0, 12);
    expect(preview.drivers[0].markerKey).not.toBe(unsaltedSha);

    const status = await searchService.getOrderSearchStatus(
      { sub: 'u-cust-1', role: Role.CUSTOMER } as any,
      'ord-multi',
    );
    expect(locationRepo.getDeliveryGroupPickupLocation).toHaveBeenCalledWith(
      'grp-2',
    );
    expect(locationRepo.getDistanceKm).toHaveBeenCalledWith(
      31.248,
      30.048,
      31.25,
      30.05,
    );
    expect(status.driverDistanceKm).toBe(0.42);
  });

  it('evicts replaced driver from live-tracking cache and cancels active Redis dispatch when admin reassigns a PREPARING order', async () => {
    const cancelActiveDispatch = jest.fn().mockResolvedValue(undefined);
    const emittedEvents: OrderStatusChangedEvent[] = [];
    const stateService = new OrdersStateService(
      {
        findById: jest.fn().mockResolvedValue({
          id: 'ord-prep',
          orderNumber: 'OTL-PREP',
          type: OrderType.STANDARD,
          status: OrderStatus.PREPARING,
          paymentMethod: 'CASH',
          paymentStatus: 'PENDING',
          distanceKm: 3,
          customerId: 'c-1',
          customer: { user: { id: 'u-cust-1' } },
          vendorFulfillments: [{ vendorId: 'v-1' }],
        }),
        assignDriver: jest.fn().mockResolvedValue({
          id: 'ord-prep',
          status: OrderStatus.PREPARING,
          revision: 5,
        }),
        freeDriver: jest.fn().mockResolvedValue(undefined),
        getOrderVendorUserIds: jest.fn().mockResolvedValue(['u-v-1']),
      } as any,
      { cancelActiveDispatch } as any,
      {} as any,
      {
        emit: jest.fn((_name: string, payload: OrderStatusChangedEvent) => {
          emittedEvents.push(payload);
        }),
      } as any,
      {
        driver: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'drv-new',
            status: DriverStatus.ONLINE,
            userId: 'u-drv-new',
            vehicleType: VehicleType.MOTORCYCLE,
            isApproved: true,
            deletedAt: null,
          }),
        },
        platformSetting: {
          findUnique: jest.fn().mockResolvedValue({
            maxActiveOrdersPerDriver: 2,
            allowMotorcycle: true,
          }),
        },
        orderDeliveryGroup: {
          findFirst: jest.fn().mockResolvedValue(null),
          findMany: jest.fn().mockResolvedValue([
            {
              id: 'grp-prep',
              sequence: 1,
              status: DeliveryGroupStatus.PREPARING,
              primaryDriverId: 'drv-old',
              assistDriverId: null,
            },
          ]),
          update: jest.fn().mockResolvedValue({}),
        },
        driverShift: { findFirst: jest.fn().mockResolvedValue(null) },
        order: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ status: OrderStatus.PREPARING }),
        },
      } as any,
      {} as any,
      undefined,
      undefined,
      undefined,
      undefined,
      { countActiveUnits: jest.fn().mockResolvedValue(0) } as any,
    );

    await stateService.adminForceAssignDriver(
      { sub: 'admin-1', role: Role.SUPER_ADMIN } as any,
      'ord-prep',
      { driverId: 'drv-new' },
    );

    expect(cancelActiveDispatch).toHaveBeenCalledWith('ord-prep');
    expect(emittedEvents).toHaveLength(1);
    expect(emittedEvents[0].previousDriverId).toBe('drv-old');

    const syncDriverActiveOrders = jest.fn().mockResolvedValue(undefined);
    const emitToUser = jest.fn().mockResolvedValue(undefined);
    const eventsHandler = new OrderEventsHandler(
      { emitToUser } as any,
      { create: jest.fn().mockResolvedValue({}) } as any,
      {} as any,
      {
        addParticipantToOrderConversation: jest.fn().mockResolvedValue({}),
        syncOrderDriverParticipants: jest.fn().mockResolvedValue({}),
      } as any,
      {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            type: OrderType.STANDARD,
            customerId: 'c-1',
            customer: { userId: 'u-cust-1' },
            vendorFulfillments: [],
            deliveryGroups: [
              {
                primaryDriver: { userId: 'u-drv-new' },
                assistDriver: null,
              },
            ],
          }),
        },
        orderDeliveryGroup: {
          findMany: jest
            .fn()
            // 1st call: groupDriverRows for ord-prep (now owned by drv-new)
            .mockResolvedValueOnce([
              {
                status: DeliveryGroupStatus.PREPARING,
                primaryDriverId: 'drv-new',
                assistDriverId: null,
                primaryDriver: { userId: 'u-drv-new' },
                assistDriver: null,
              },
            ])
            // 2nd call: refreshDriverTracking for drv-new
            .mockResolvedValueOnce([
              {
                orderId: 'ord-prep',
                order: { customerId: 'c-1', customer: { userId: 'u-cust-1' } },
              },
            ])
            // 3rd call: refreshDriverTracking for drv-old (no remaining active orders)
            .mockResolvedValueOnce([]),
        },
        driver: {
          findUnique: jest.fn().mockResolvedValue({ userId: 'u-drv-old' }),
        },
      } as any,
      { syncDriverActiveOrders } as any,
    );

    await eventsHandler.handleOrderStatusChanged(emittedEvents[0]);

    expect(emitToUser).toHaveBeenCalledWith(
      'u-drv-old',
      WS_EVENTS.ORDER_STATUS,
      expect.objectContaining({ orderId: 'ord-prep' }),
    );
    expect(syncDriverActiveOrders).toHaveBeenCalledWith('drv-old', []);
    expect(syncDriverActiveOrders).toHaveBeenCalledWith('drv-new', [
      { orderId: 'ord-prep', customerUserId: 'u-cust-1' },
    ]);
  });

  it('cleans up pending candidate sets, dispatch state, and expiry job if broadcastOffers fails midway', async () => {
    const releaseActiveClaim = jest.fn().mockResolvedValue(true);
    const deleteBroadcast = jest.fn().mockResolvedValue(undefined);
    const deleteDispatchState = jest.fn().mockResolvedValue(undefined);
    const removeDispatchForCandidates = jest.fn().mockResolvedValue(undefined);
    const expireRemove = jest.fn().mockResolvedValue(undefined);

    const dispatchService = new DispatchService(
      {
        saveBroadcast: jest.fn().mockResolvedValue(undefined),
        acquireActiveClaim: jest.fn().mockResolvedValue(true),
        saveDispatchState: jest.fn().mockResolvedValue(undefined),
        addDriverPending: jest
          .fn()
          .mockRejectedValueOnce(new Error('Redis connection blip')),
        releaseActiveClaim,
        deleteBroadcast,
        deleteDispatchState,
        removeDispatchForCandidates,
      } as any,
      {} as any,
      {} as any,
      { emit: jest.fn() } as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {
        add: jest.fn().mockResolvedValue(undefined),
        getJob: jest.fn().mockResolvedValue({ remove: expireRemove }),
      } as any,
      {} as any,
    );

    await expect(
      (dispatchService as any).broadcastOffers({
        dispatchId: 'disp-fail-1',
        orderId: 'ord-1',
        orderNumber: 'OTL-1',
        orderType: OrderType.STANDARD,
        requestedVehicleType: null,
        group: { id: 'grp-1' },
        candidates: [{ driverId: 'drv-1', userId: 'u-1' }],
        attempt: 1,
        excludeDriverIds: [],
        timeoutSecs: 30,
        expiresAt: new Date(Date.now() + 30_000),
        dispatchDeliveryFee: 20,
      }),
    ).rejects.toThrow('Redis connection blip');

    expect(releaseActiveClaim).toHaveBeenCalledWith('grp-1', 'disp-fail-1');
    expect(deleteBroadcast).toHaveBeenCalledWith('disp-fail-1');
    expect(deleteDispatchState).toHaveBeenCalledWith('grp-1');
    expect(removeDispatchForCandidates).toHaveBeenCalledWith(
      [{ driverId: 'drv-1', userId: 'u-1' }],
      'disp-fail-1',
    );
    expect(expireRemove).toHaveBeenCalledTimes(1);
  });

  it('micro-caches 1Hz tracking settings with immediate invalidation, guards polar precision reduction, and computes OrderGeoRepository distance in memory', async () => {
    // 1. Polar / out-of-range precision reduction safety
    const poleMasked = applyPrecisionReduction(179.9999, 90, 500);
    expect(Number.isFinite(poleMasked.lat)).toBe(true);
    expect(Number.isFinite(poleMasked.lng)).toBe(true);
    expect(poleMasked.lat).toBeGreaterThanOrEqual(-90);
    expect(poleMasked.lat).toBeLessThanOrEqual(90);
    expect(poleMasked.lng).toBeGreaterThanOrEqual(-180);
    expect(poleMasked.lng).toBeLessThanOrEqual(180);
    expect(applyPrecisionReduction(31.23, 30.04, Number.NaN)).toEqual({
      lng: 31.23,
      lat: 30.04,
    });

    // 2. OrderGeoRepository.getDistanceKm runs in memory without hitting Prisma
    const queryRaw = jest.fn();
    const orderGeoRepo = new OrderGeoRepository({ $queryRaw: queryRaw } as any);
    const dist = await orderGeoRepo.getDistanceKm(
      31.2357,
      30.0444,
      31.26,
      29.96,
    );
    expect(dist).toBeGreaterThan(9);
    expect(queryRaw).not.toHaveBeenCalled();

    // 3. DriverTrackingService micro-caches platformSettings across 1Hz pings and invalidates on SETTINGS_UPDATED
    const getSettings = jest
      .fn()
      .mockResolvedValueOnce({
        driverLocationFreshnessTtlSecs: 60,
        driverLocationPrecisionMeters: 50,
      })
      .mockResolvedValueOnce({
        driverLocationFreshnessTtlSecs: 90,
        driverLocationPrecisionMeters: 200,
      });
    const redis = {
      get: jest
        .fn()
        .mockResolvedValueOnce('drv-1')
        .mockResolvedValueOnce(null)
        .mockResolvedValueOnce('drv-1')
        .mockResolvedValueOnce(null)
        .mockResolvedValueOnce('drv-1')
        .mockResolvedValueOnce(null),
      geoadd: jest.fn().mockResolvedValue(1),
      set: jest.fn().mockResolvedValue(undefined),
    };
    const tracking = new DriverTrackingService(
      new LocationRepository({} as any, redis as any),
      { getSettings } as any,
      { emit: jest.fn() } as any,
    );

    await tracking.processLiveLocationUpdate('u-drv-1', 31.24, 30.04);
    await tracking.processLiveLocationUpdate('u-drv-1', 31.241, 30.041);
    expect(getSettings).toHaveBeenCalledTimes(1);

    tracking.invalidateTrackingSettingsCache();
    await tracking.processLiveLocationUpdate('u-drv-1', 31.242, 30.042);
    expect(getSettings).toHaveBeenCalledTimes(2);
    expect(redis.set).toHaveBeenLastCalledWith(
      'otlobegy:driver-location-ts:drv-1',
      expect.any(String),
      90,
    );
  });

  it('evicts geo presence & emits DRIVER_STATUS_CHANGED when admin unapproves or suspends via adminUpdateDriver, and uses GiST envelope in getNearbyVendors', async () => {
    const evictDriverPresence = jest.fn().mockResolvedValue(undefined);
    const emit = jest.fn();
    const adminService = new DriverAdminService(
      {
        findById: jest.fn().mockResolvedValue({
          id: 'drv-7',
          userId: 'u-drv-7',
          status: DriverStatus.ONLINE,
          tier: 'SILVER',
          isApproved: true,
        }),
        update: jest.fn().mockResolvedValue({}),
      } as any,
      {
        user: {
          findUnique: jest.fn().mockResolvedValue({ role: Role.SUPER_ADMIN }),
        },
      } as any,
      {} as any,
      { evictDriverPresence } as any,
      {} as any,
      { emit } as any,
    );

    await adminService.adminUpdateDriver('drv-7', 'admin-1', {
      status: DriverStatus.SUSPENDED,
      isApproved: false,
    });

    expect(evictDriverPresence).toHaveBeenCalledWith('drv-7', 'u-drv-7');
    expect(emit).toHaveBeenCalledWith(
      EVENTS.DRIVER_STATUS_CHANGED,
      expect.objectContaining({
        driverId: 'drv-7',
        driverUserId: 'u-drv-7',
        oldStatus: DriverStatus.ONLINE,
        newStatus: DriverStatus.SUSPENDED,
      }),
    );

    // DriversService.getNearbyVendors uses PostGIS GiST envelope & scopes order aggregation to top_branches
    const queryRaw = jest.fn().mockResolvedValue([]);
    const driversService = new DriversService(
      { findByUserId: jest.fn().mockResolvedValue({ id: 'drv-7' }) } as any,
      {} as any,
      { emit: jest.fn() } as any,
      { $queryRaw: queryRaw } as any,
    );
    await driversService.getNearbyVendors('u-drv-7', 30.0444, 31.2357, 5, 3);
    const sqlText = (queryRaw.mock.calls[0][0] as readonly string[]).join('?');
    expect(sqlText).toContain('ST_MakeEnvelope(');
    expect(sqlText).toContain('WHERE f."vendorId" IN (SELECT vendor_id FROM top_branches)');
  });

  it('serializes concurrent multi-group search tracker publishes without losing contacted drivers and coalesces thundering-herd nearby previews', async () => {
    let savedSnapshot: any = null;
    const tracker = new DispatchSearchTracker(
      {
        getSearchSnapshot: jest.fn(async () => savedSnapshot),
        saveSearchSnapshot: jest.fn(async (_id, snap) => {
          // Simulate async Redis write latency to expose RMW races if unserialized
          await new Promise((r) => setTimeout(r, 5));
          savedSnapshot = snap;
        }),
      } as any,
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchMaxAttempts: 5,
          driverAcceptTimeoutSecs: 30,
          driverSearchRadiusKm: 3,
          driverSearchRadiusStepKm: 3,
          driverSearchRadiusMaxKm: 15,
        }),
      } as any,
    );

    await Promise.all([
      tracker.publishPhase({
        orderId: 'ord-conc',
        orderNumber: 'OTL-CONC',
        orderType: OrderType.STANDARD,
        orderStatus: OrderStatus.LOOKING_FOR_DRIVER,
        customerUserId: 'u-cust-1',
        phase: DriverSearchPhase.CONTACTING_DRIVERS,
        contactedDriverIds: ['drv-a', 'drv-b'],
      }),
      tracker.publishPhase({
        orderId: 'ord-conc',
        orderNumber: 'OTL-CONC',
        orderType: OrderType.STANDARD,
        orderStatus: OrderStatus.LOOKING_FOR_DRIVER,
        customerUserId: 'u-cust-1',
        phase: DriverSearchPhase.CONTACTING_DRIVERS,
        contactedDriverIds: ['drv-c', 'drv-d'],
      }),
    ]);

    expect(savedSnapshot.totalContactedDriverIds).toEqual(
      expect.arrayContaining(['drv-a', 'drv-b', 'drv-c', 'drv-d']),
    );

    // Once matched, sibling wave updates preserve DRIVER_FOUND phase alongside DRIVER_ASSIGNED status
    await tracker.publishPhase({
      orderId: 'ord-conc',
      orderStatus: OrderStatus.DRIVER_ASSIGNED,
      phase: DriverSearchPhase.DRIVER_FOUND,
    });
    await tracker.publishPhase({
      orderId: 'ord-conc',
      orderStatus: OrderStatus.LOOKING_FOR_DRIVER,
      phase: DriverSearchPhase.NO_DRIVERS_IN_WAVE,
    });
    expect(savedSnapshot.orderStatus).toBe(OrderStatus.DRIVER_ASSIGNED);
    expect(savedSnapshot.phase).toBe(DriverSearchPhase.DRIVER_FOUND);

    // Single-flight coalescing on OrderSearchService.getNearbyDriversPreview
    const findNearbyDrivers = jest.fn(async () => {
      await new Promise((r) => setTimeout(r, 15));
      return [
        {
          id: 'drv-1',
          userId: 'u-1',
          vehicleType: VehicleType.CAR,
          distanceKm: 0.5,
          activeShiftId: null,
        },
      ];
    });
    const searchService = new OrderSearchService(
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchRadiusKm: 3,
          allowCar: true,
        }),
      } as any,
      { findNearbyDrivers } as any,
      {} as any,
      {
        getLiveDriverLocations: jest.fn().mockResolvedValue(
          new Map([['drv-1', { lng: 31.24, lat: 30.04, isFresh: true }]]),
        ),
      } as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
    );

    const [p1, p2, p3] = await Promise.all([
      searchService.getNearbyDriversPreview({
        lat: 30.0444,
        lng: 31.2357,
        type: OrderType.RIDE,
      }),
      searchService.getNearbyDriversPreview({
        lat: 30.0444,
        lng: 31.2357,
        type: OrderType.RIDE,
      }),
      searchService.getNearbyDriversPreview({
        lat: 30.0444,
        lng: 31.2357,
        type: OrderType.RIDE,
      }),
    ]);
    expect(findNearbyDrivers).toHaveBeenCalledTimes(1);
    expect(p1.count).toBe(1);
    expect(p2.count).toBe(1);
    expect(p3.count).toBe(1);
  });

  it('enforces batching corridor inside transactional acceptance so concurrent offers on opposite sides of the city cannot bypass corridor limits, while allowing in-corridor stacked orders', async () => {
    const buildHarness = (withinCorridor: boolean) => {
      const isDriverWithinBatchCorridor = jest
        .fn()
        .mockResolvedValue(withinCorridor);
      const tx = {
        $queryRaw: jest.fn().mockResolvedValue([]),
        order: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ status: OrderStatus.LOOKING_FOR_DRIVER }),
          update: jest.fn().mockResolvedValue({ revision: 3 }),
        },
        driver: {
          findUnique: jest.fn().mockResolvedValue({
            tier: 'SILVER',
            vehicleType: VehicleType.MOTORCYCLE,
            isApproved: true,
            deletedAt: null,
            hasUnpaidCommission: false,
          }),
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        orderDeliveryGroup: {
          findFirst: jest.fn().mockResolvedValue(null), // no active RIDE
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        orderDispatch: {
          create: jest.fn().mockResolvedValue({}),
          createMany: jest.fn().mockResolvedValue({ count: 0 }),
        },
        orderStatusEvent: {
          create: jest.fn().mockResolvedValue({}),
        },
      };

      const prisma = {
        $transaction: jest.fn((cb: any) => Promise.resolve(cb(tx))),
        order: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'ord-2',
            orderNumber: 'OTL-BATCH-2',
            type: OrderType.STANDARD,
            requestedVehicleType: null,
            status: OrderStatus.LOOKING_FOR_DRIVER,
            paymentMethod: 'CASH_ON_DELIVERY',
            paymentStatus: 'PENDING',
            upfrontAmount: 0,
            customerId: 'cust-2',
            distanceKm: 3.0,
            customer: { userId: 'u-cust-2' },
            vendorFulfillments: [
              {
                id: 'ff-2',
                vendorId: 'v-2',
                vendorBranchId: 'br-2',
                status: 'ACCEPTED',
                groups: [{ deliveryGroupId: 'grp-2' }],
              },
            ],
            deliveryGroups: [
              {
                id: 'grp-2',
                status: DeliveryGroupStatus.LOOKING_FOR_DRIVER,
                primaryDriverId: null,
              },
            ],
          }),
        },
        orderVendorFulfillment: { findMany: jest.fn().mockResolvedValue([]) },
      };

      const service = new DispatchLifecycleService(
        {
          getBroadcast: jest.fn().mockResolvedValue({
            dispatchId: 'disp-batch-2',
            orderId: 'ord-2',
            deliveryGroupId: 'grp-2',
            type: OrderType.STANDARD,
            candidates: [
              {
                driverId: 'drv-1',
                userId: 'u-drv-1',
                driverShiftId: null,
                deliveryGroupId: 'grp-2',
                distanceKm: 1.0,
                estimatedEarnings: 25,
                isStacked: false,
              },
            ],
            expiresAt: new Date(Date.now() + 30_000).toISOString(),
          }),
          getRejectedDriverIds: jest.fn().mockResolvedValue([]),
          deleteBroadcast: jest.fn().mockResolvedValue(undefined),
          releaseActiveClaim: jest.fn().mockResolvedValue(true),
          deleteDispatchState: jest.fn().mockResolvedValue(undefined),
          deleteRejectedSet: jest.fn().mockResolvedValue(undefined),
          removeDispatchForCandidates: jest.fn().mockResolvedValue(undefined),
          createTerminalRecords: jest.fn().mockResolvedValue(undefined),
        } as any,
        {
          getSettings: jest.fn().mockResolvedValue({
            maxActiveOrdersPerDriver: 2,
            driverShiftsEnabled: false,
            allowMotorcycle: true,
            batchMaxVendorDistanceKm: 2.0,
            batchMaxCustomerDistanceKm: 2.5,
          }),
        } as any,
        { emit: jest.fn() } as any,
        prisma as any,
        {
          getOrderLocationContext: jest.fn().mockResolvedValue({
            lng: 31.23,
            lat: 30.04,
            deliveryLng: 31.26,
            deliveryLat: 30.06,
          }),
          getDeliveryGroupPickupLocation: jest
            .fn()
            .mockResolvedValue({ lng: 31.23, lat: 30.04 }),
          getDistanceKm: jest.fn().mockResolvedValue(3.0),
          isDriverWithinBatchCorridor,
        } as any,
        { add: jest.fn() } as any,
        { add: jest.fn().mockResolvedValue(undefined) } as any,
        {
          record: jest.fn().mockResolvedValue(undefined),
          markProcessed: jest.fn().mockResolvedValue(undefined),
        } as any,
        { onOrderStatusChanged: jest.fn().mockResolvedValue(undefined) } as any,
        { countActiveUnits: jest.fn().mockResolvedValue(1) } as any, // already carrying Order 1
      );

      return { service, isDriverWithinBatchCorridor, tx };
    };

    // Off-corridor second offer is rejected inside the locked transaction
    const offCorridor = buildHarness(false);
    await expect(
      offCorridor.service.handleAcceptance('disp-batch-2', 'drv-1'),
    ).rejects.toThrow(OrderErrors.DRIVER_ALREADY_ON_ORDER);
    expect(offCorridor.isDriverWithinBatchCorridor).toHaveBeenCalledWith(
      offCorridor.tx,
      expect.objectContaining({
        driverId: 'drv-1',
        pickupLocation: { lng: 31.23, lat: 30.04 },
        dropoffLocation: { lng: 31.26, lat: 30.06 },
        maxVendorMeters: 2000,
        maxCustomerMeters: 2500,
      }),
    );

    // In-corridor second offer succeeds and marks isStacked: true
    const inCorridor = buildHarness(true);
    await expect(
      inCorridor.service.handleAcceptance('disp-batch-2', 'drv-1'),
    ).resolves.toBe(true);
    expect(inCorridor.tx.orderDeliveryGroup.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          primaryDriverId: 'drv-1',
          isStacked: true,
        }),
      }),
    );
  });

  it('DriverAssistMatchingService honors driverSearchRadiusMaxKm, requires fresh geo hits, and never falls back to a nationwide driver scan', async () => {
    const georadiusDrivers = jest.fn().mockResolvedValue([]);
    const filterFreshDriverIds = jest.fn().mockResolvedValue(new Set<string>());
    const driverFindMany = jest.fn().mockResolvedValue([]);

    const matchingEmpty = new DriverAssistMatchingService(
      {
        orderDeliveryGroup: {
          findUnique: jest.fn().mockResolvedValue({ primaryDriverId: 'drv-p' }),
          findMany: jest.fn().mockResolvedValue([]),
        },
        order: {
          findUnique: jest.fn().mockResolvedValue({
            type: OrderType.STANDARD,
            requestedVehicleType: null,
            distanceKm: 2,
          }),
        },
        driver: { findMany: driverFindMany },
      } as any,
      { emit: jest.fn() } as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchRadiusMaxKm: 6,
          driverSearchGeoCandidateLimit: 120,
          driverShiftsEnabled: false,
          allowMotorcycle: true,
          allowBicycle: true,
          allowCar: true,
          allowMinibus: true,
          allowTukTuk: true,
          allowMotorTricycle: true,
          allowQuarterTruck: true,
          allowHalfTruck: true,
          maxKmForBicycle: 5,
        }),
      } as any,
      {
        getDeliveryGroupPickupLocation: jest
          .fn()
          .mockResolvedValue({ lng: 31.23, lat: 30.04 }),
        getOrderLocationContext: jest
          .fn()
          .mockResolvedValue({ lng: 31.23, lat: 30.04 }),
        georadiusDrivers,
        filterFreshDriverIds,
        getLiveDriverLocations: jest.fn().mockResolvedValue(new Map()),
        getPersistedDriverLocations: jest.fn().mockResolvedValue(new Map()),
      } as any,
      {} as any,
    );

    // 1. Empty georadius result returns [] immediately (no nationwide DB fallback) and passes exact configured 6km radius
    await expect(
      matchingEmpty.findBestCandidate({
        deliveryGroupId: 'grp-1',
        orderId: 'ord-1',
      }),
    ).rejects.toThrow();
    expect(georadiusDrivers).toHaveBeenCalledWith(31.23, 30.04, 6, 120);
    expect(driverFindMany).not.toHaveBeenCalled();

    // 2. Stale geo hit is excluded via filterFreshDriverIds; out-of-radius candidate is rejected by distance guard
    georadiusDrivers.mockResolvedValueOnce([
      { member: 'drv-p', distanceKm: 0.1 },
      { member: 'drv-stale', distanceKm: 0.5 },
      { member: 'drv-far-moved', distanceKm: 5.5 },
      { member: 'drv-fresh-near', distanceKm: 1.2 },
    ]);
    filterFreshDriverIds.mockResolvedValueOnce(
      new Set(['drv-far-moved', 'drv-fresh-near']),
    );
    driverFindMany.mockResolvedValueOnce([
      { id: 'drv-far-moved', vehicleType: VehicleType.MOTORCYCLE },
      { id: 'drv-fresh-near', vehicleType: VehicleType.MOTORCYCLE },
    ]);
    (matchingEmpty as any).locationRepository.getLiveDriverLocations = jest
      .fn()
      .mockResolvedValue(
        new Map([
          // Moved outside the 6km cap between GEORADIUS and location fetch
          ['drv-far-moved', { lng: 31.35, lat: 30.15, isFresh: true }],
          ['drv-fresh-near', { lng: 31.235, lat: 30.045, isFresh: true }],
        ]),
      );

    const best = await matchingEmpty.findBestCandidate({
      deliveryGroupId: 'grp-1',
      orderId: 'ord-1',
    });
    expect(best).toBe('drv-fresh-near');
    expect(driverFindMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          id: { in: ['drv-far-moved', 'drv-fresh-near'] },
        }),
      }),
    );
  });
});
