import { RoutingService } from './routing.service';
import { OrderGeoRepository } from '../orders/repositories/order-geo.repository';

describe('RoutingService road driving distances & OrderGeoRepository parity', () => {
  const originalFetch = global.fetch;

  afterEach(() => {
    global.fetch = originalFetch;
    jest.restoreAllMocks();
  });

  it('batch-computes branch->customer road distances in one OSRM table call and reuses cache for checkout', async () => {
    const fetchMock = jest.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        code: 'Ok',
        distances: [[12190], [6560]],
        durations: [[828], [486]],
      }),
    });
    global.fetch = fetchMock as any;

    const redisStore = new Map<string, string>();
    const redisMock: any = {
      get: jest.fn(async (k: string) => redisStore.get(k) ?? null),
      set: jest.fn(async (k: string, v: string) => {
        redisStore.set(k, v);
      }),
    };

    const routing = new RoutingService(redisMock);
    const wekala = { lat: 31.03695, lng: 31.33974 };
    const blaban = { lat: 31.04033, lng: 31.37799 };
    const customer = { lat: 30.9995, lng: 31.412 };

    const batch = await routing.computeRoadDistancesToDestination(
      [wekala, blaban],
      customer,
    );

    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(String(fetchMock.mock.calls[0][0])).toContain(
      '/table/v1/driving/31.412,30.9995;31.33974,31.03695;31.37799,31.04033?sources=1;2&destinations=0&annotations=distance,duration',
    );
    expect(batch[0]).toEqual({
      distanceKm: 12.19,
      durationSeconds: 828,
      isRoadRoute: true,
      source: 'osrm',
    });
    expect(batch[1]).toEqual({
      distanceKm: 6.56,
      durationSeconds: 486,
      isRoadRoute: true,
      source: 'osrm',
    });

    // Checkout call for the same branch -> customer hits L1 cache with zero extra HTTP calls
    const geoRepo = new OrderGeoRepository({} as any, routing);
    const checkoutDist = await geoRepo.getDistanceKm(
      wekala.lng,
      wekala.lat,
      customer.lng,
      customer.lat,
    );
    expect(checkoutDist).toBe(12.19);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('falls back to straight-line haversineKm on OSRM failure without caching fallback', async () => {
    const fetchMock = jest.fn().mockRejectedValue(new Error('OSRM timeout'));
    global.fetch = fetchMock as any;

    const redisMock: any = {
      get: jest.fn().mockResolvedValue(null),
      set: jest.fn(),
    };

    const routing = new RoutingService(redisMock);
    const res = await routing.computeRoadDistanceKm(
      { lat: 31.03695, lng: 31.33974 },
      { lat: 30.9995, lng: 31.412 },
    );

    expect(res.isRoadRoute).toBe(false);
    expect(res.source).toBe('fallback');
    expect(res.distanceKm).toBeGreaterThan(7.9);
    expect(res.distanceKm).toBeLessThan(8.2);
    expect(redisMock.set).not.toHaveBeenCalled();

    // Next call retries OSRM since fallback was not cached
    fetchMock.mockResolvedValueOnce({
      ok: true,
      json: async () => ({
        code: 'Ok',
        distances: [[12190]],
        durations: [[828]],
      }),
    });
    const retry = await routing.computeRoadDistanceKm(
      { lat: 31.03695, lng: 31.33974 },
      { lat: 30.9995, lng: 31.412 },
    );
    expect(retry.isRoadRoute).toBe(true);
    expect(retry.distanceKm).toBe(12.19);
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });
});
