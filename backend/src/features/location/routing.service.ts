import { Injectable, Logger, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { GeoPoint, haversineKm } from '../../common/geo/geo.utils';
import {
  deduplicateAdjacentWaypoints,
  encodePolyline,
  isValidGeoPoint,
} from '../../common/geo/polyline.utils';

export type RouteSource = 'osrm' | 'fallback';

export interface RouteCoordinate {
  latitude: number;
  longitude: number;
}

export interface ComputedRouteResult {
  encodedPolyline: string;
  coordinates: RouteCoordinate[];
  waypoints: RouteCoordinate[];
  distanceMeters: number;
  durationSeconds: number;
  isRoadRoute: boolean;
  source: RouteSource;
}

export interface RoadDistanceResult {
  distanceKm: number;
  durationSeconds: number | null;
  isRoadRoute: boolean;
  source: RouteSource;
}

interface OsrmRouteApiResponse {
  code?: string;
  routes?: Array<{
    distance?: number;
    duration?: number;
    geometry?: {
      coordinates?: Array<[number, number]>;
    };
  }>;
}

interface OsrmTableApiResponse {
  code?: string;
  distances?: Array<Array<number | null>>;
  durations?: Array<Array<number | null>>;
}

const DEFAULT_OSRM_BASE_URL = 'https://router.project-osrm.org';
const ROUTE_CACHE_KEY_PREFIX = 'otlobegy:route:v1:';
const PAIR_CACHE_KEY_PREFIX = 'otlobegy:road_pair:v1:';
const ROUTE_CACHE_TTL_SECONDS = 900; // 15 minutes
const OSRM_TIMEOUT_MS = 3500;
const MAX_L1_CACHE_ENTRIES = 250;
const MAX_PAIR_L1_CACHE_ENTRIES = 1000;
const OSRM_TABLE_BATCH_SIZE = 50;
const MIN_ROUTABLE_PATH_KM = 0.015; // 15m

/**
 * Shared road-routing service computing driving directions and encoded polylines
 * along ordered waypoints via OSRM with Redis + bounded L1 caching and
 * graceful straight-chord fallback when offline/unreachable.
 */
@Injectable()
export class RoutingService {
  private readonly logger = new Logger(RoutingService.name);
  private readonly l1Cache = new Map<
    string,
    { value: ComputedRouteResult; expiresAt: number }
  >();
  private readonly inFlight = new Map<string, Promise<ComputedRouteResult>>();
  private readonly pairL1Cache = new Map<
    string,
    { value: RoadDistanceResult; expiresAt: number }
  >();
  private readonly pairInFlight = new Map<
    string,
    Promise<RoadDistanceResult>
  >();

  constructor(
    @Optional() private readonly redis?: RedisService,
    @Optional() private readonly configService?: ConfigService,
  ) {}

  async computeRoute(
    rawWaypoints: readonly GeoPoint[],
  ): Promise<ComputedRouteResult> {
    const validInput = rawWaypoints.filter(isValidGeoPoint);
    if (validInput.length < 2) {
      return this.buildFallbackRoute(validInput);
    }

    const waypoints = deduplicateAdjacentWaypoints(
      validInput,
      MIN_ROUTABLE_PATH_KM,
    );
    if (waypoints.length < 2) {
      return this.buildFallbackRoute(validInput);
    }

    const totalStraightKm = this.computeTotalStraightKm(waypoints);
    if (totalStraightKm < MIN_ROUTABLE_PATH_KM) {
      return this.buildFallbackRoute(waypoints);
    }

    const cacheSuffix = waypoints
      .map((p) => `${p.lat.toFixed(5)},${p.lng.toFixed(5)}`)
      .join('|');
    const cacheKey = `${ROUTE_CACHE_KEY_PREFIX}${cacheSuffix}`;

    const l1Hit = this.readL1Cache(cacheKey);
    if (l1Hit) return l1Hit;

    const redisHit = await this.readRedisCache(cacheKey);
    if (redisHit) {
      this.writeL1Cache(cacheKey, redisHit);
      return redisHit;
    }

    const existingPromise = this.inFlight.get(cacheKey);
    if (existingPromise) {
      return existingPromise;
    }

    const pending = this.fetchAndCacheRoute(cacheKey, waypoints).finally(() => {
      this.inFlight.delete(cacheKey);
    });
    this.inFlight.set(cacheKey, pending);
    return pending;
  }

  /**
   * Computes driving road distance (km) and duration (s) for a single
   * directed pair (`from` -> `to`) via OSRM Table API, sharing the exact same
   * L1 + Redis cache as [computeRoadDistancesToDestination].
   * Falls back to straight-line `haversineKm` when OSRM is unreachable.
   */
  async computeRoadDistanceKm(
    from: GeoPoint,
    to: GeoPoint,
  ): Promise<RoadDistanceResult> {
    if (!isValidGeoPoint(from) || !isValidGeoPoint(to)) {
      return {
        distanceKm: 0,
        durationSeconds: null,
        isRoadRoute: false,
        source: 'fallback',
      };
    }

    const straightKm = haversineKm(from, to);
    if (straightKm < MIN_ROUTABLE_PATH_KM) {
      return {
        distanceKm: straightKm,
        durationSeconds: 0,
        isRoadRoute: false,
        source: 'fallback',
      };
    }

    const cacheKey = this.buildPairCacheKey(from, to);
    const l1Hit = this.readPairL1Cache(cacheKey);
    if (l1Hit) return l1Hit;

    const redisHit = await this.readPairRedisCache(cacheKey);
    if (redisHit) {
      this.writePairL1Cache(cacheKey, redisHit);
      return redisHit;
    }

    const existing = this.pairInFlight.get(cacheKey);
    if (existing) return existing;

    const pending = this.fetchRoadTableChunk([from], to)
      .then((results) => results[0] ?? this.buildPairFallback(straightKm))
      .finally(() => {
        this.pairInFlight.delete(cacheKey);
      });
    this.pairInFlight.set(cacheKey, pending);
    return pending;
  }

  /**
   * Batch-computes driving road distances (km) and durations (s) from multiple
   * `sources` (e.g. store branches) TO a single `destination` (e.g. customer)
   * using a single OSRM `/table/v1/driving` call per 50 uncached sources.
   * Each resolved pair is cached individually so subsequent checkout calls
   * reuse the exact same distance with zero extra OSRM latency.
   */
  async computeRoadDistancesToDestination(
    sources: readonly GeoPoint[],
    destination: GeoPoint,
  ): Promise<RoadDistanceResult[]> {
    if (sources.length === 0) return [];
    if (!isValidGeoPoint(destination)) {
      return sources.map(() => ({
        distanceKm: 0,
        durationSeconds: null,
        isRoadRoute: false,
        source: 'fallback',
      }));
    }

    const results: Array<RoadDistanceResult | null> = new Array(
      sources.length,
    ).fill(null);
    const misses: Array<{ index: number; point: GeoPoint; straightKm: number }> =
      [];

    for (let i = 0; i < sources.length; i++) {
      const src = sources[i];
      if (!isValidGeoPoint(src)) {
        results[i] = {
          distanceKm: 0,
          durationSeconds: null,
          isRoadRoute: false,
          source: 'fallback',
        };
        continue;
      }

      const straightKm = haversineKm(src, destination);
      if (straightKm < MIN_ROUTABLE_PATH_KM) {
        results[i] = {
          distanceKm: straightKm,
          durationSeconds: 0,
          isRoadRoute: false,
          source: 'fallback',
        };
        continue;
      }

      const key = this.buildPairCacheKey(src, destination);
      const l1Hit = this.readPairL1Cache(key);
      if (l1Hit) {
        results[i] = l1Hit;
        continue;
      }

      const redisHit = await this.readPairRedisCache(key);
      if (redisHit) {
        this.writePairL1Cache(key, redisHit);
        results[i] = redisHit;
        continue;
      }

      misses.push({ index: i, point: src, straightKm });
    }

    if (misses.length > 0) {
      for (
        let offset = 0;
        offset < misses.length;
        offset += OSRM_TABLE_BATCH_SIZE
      ) {
        const chunk = misses.slice(offset, offset + OSRM_TABLE_BATCH_SIZE);
        const chunkResults = await this.fetchRoadTableChunk(
          chunk.map((c) => c.point),
          destination,
        );
        for (let j = 0; j < chunk.length; j++) {
          results[chunk[j].index] =
            chunkResults[j] ?? this.buildPairFallback(chunk[j].straightKm);
        }
      }
    }

    return results.map(
      (entry, i) =>
        entry ??
        this.buildPairFallback(
          isValidGeoPoint(sources[i]) ? haversineKm(sources[i], destination) : 0,
        ),
    );
  }

  private async fetchRoadTableChunk(
    sources: readonly GeoPoint[],
    destination: GeoPoint,
  ): Promise<RoadDistanceResult[]> {
    const fallbacks = sources.map((src) =>
      this.buildPairFallback(haversineKm(src, destination)),
    );
    if (sources.length === 0) return [];

    // Coordinate 0 is destination; coordinates 1..N are sources.
    const coords = [
      `${destination.lng},${destination.lat}`,
      ...sources.map((s) => `${s.lng},${s.lat}`),
    ].join(';');
    const sourceIndices = sources.map((_, idx) => idx + 1).join(';');
    const url =
      `${this.getBaseUrl()}/table/v1/driving/${coords}` +
      `?sources=${sourceIndices}&destinations=0&annotations=distance,duration`;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), OSRM_TIMEOUT_MS);

    try {
      const response = await fetch(url, {
        method: 'GET',
        signal: controller.signal,
        headers: {
          Accept: 'application/json',
        },
      });

      if (!response.ok) {
        this.logger.warn(
          `OSRM table returned HTTP ${response.status} for ${sources.length} sources`,
        );
        return fallbacks;
      }

      const payload = (await response.json()) as OsrmTableApiResponse;
      if (payload?.code !== 'Ok' || !Array.isArray(payload.distances)) {
        this.logger.warn(
          `OSRM table returned non-Ok payload (${payload?.code ?? 'unknown'})`,
        );
        return fallbacks;
      }

      const resolved: RoadDistanceResult[] = [];
      for (let i = 0; i < sources.length; i++) {
        const rawMeters = payload.distances[i]?.[0];
        const rawSeconds = payload.durations?.[i]?.[0];
        if (
          typeof rawMeters === 'number' &&
          Number.isFinite(rawMeters) &&
          rawMeters >= 0
        ) {
          const distanceKm = rawMeters / 1000.0;
          const durationSeconds =
            typeof rawSeconds === 'number' &&
            Number.isFinite(rawSeconds) &&
            rawSeconds >= 0
              ? Math.round(rawSeconds)
              : null;
          const entry: RoadDistanceResult = {
            distanceKm,
            durationSeconds,
            isRoadRoute: true,
            source: 'osrm',
          };
          const cacheKey = this.buildPairCacheKey(sources[i], destination);
          this.writePairL1Cache(cacheKey, entry);
          await this.writePairRedisCache(cacheKey, entry);
          resolved.push(entry);
        } else {
          resolved.push(fallbacks[i]);
        }
      }
      return resolved;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      this.logger.warn(`OSRM road table fetch failed: ${message}`);
      return fallbacks;
    } finally {
      clearTimeout(timer);
    }
  }

  private buildPairCacheKey(from: GeoPoint, to: GeoPoint): string {
    return (
      `${PAIR_CACHE_KEY_PREFIX}` +
      `${from.lat.toFixed(4)},${from.lng.toFixed(4)}->` +
      `${to.lat.toFixed(4)},${to.lng.toFixed(4)}`
    );
  }

  private buildPairFallback(straightKm: number): RoadDistanceResult {
    return {
      distanceKm: Number.isFinite(straightKm) && straightKm > 0 ? straightKm : 0,
      durationSeconds: null,
      isRoadRoute: false,
      source: 'fallback',
    };
  }

  private readPairL1Cache(cacheKey: string): RoadDistanceResult | null {
    const hit = this.pairL1Cache.get(cacheKey);
    if (!hit) return null;
    if (Date.now() >= hit.expiresAt) {
      this.pairL1Cache.delete(cacheKey);
      return null;
    }
    this.pairL1Cache.delete(cacheKey);
    this.pairL1Cache.set(cacheKey, hit);
    return hit.value;
  }

  private writePairL1Cache(cacheKey: string, value: RoadDistanceResult): void {
    if (this.pairL1Cache.size >= MAX_PAIR_L1_CACHE_ENTRIES) {
      const oldest = this.pairL1Cache.keys().next();
      if (!oldest.done) this.pairL1Cache.delete(oldest.value);
    }
    this.pairL1Cache.set(cacheKey, {
      value,
      expiresAt: Date.now() + ROUTE_CACHE_TTL_SECONDS * 1000,
    });
  }

  private async readPairRedisCache(
    cacheKey: string,
  ): Promise<RoadDistanceResult | null> {
    if (!this.redis) return null;
    try {
      const raw = await this.redis.get(cacheKey);
      if (!raw) return null;
      const parsed = JSON.parse(raw) as RoadDistanceResult;
      if (
        parsed?.isRoadRoute !== true ||
        typeof parsed.distanceKm !== 'number' ||
        !Number.isFinite(parsed.distanceKm) ||
        parsed.distanceKm < 0
      ) {
        return null;
      }
      return parsed;
    } catch {
      return null;
    }
  }

  private async writePairRedisCache(
    cacheKey: string,
    value: RoadDistanceResult,
  ): Promise<void> {
    if (!this.redis) return;
    try {
      await this.redis.set(
        cacheKey,
        JSON.stringify(value),
        ROUTE_CACHE_TTL_SECONDS,
      );
    } catch (error) {
      this.logger.warn(
        `Failed to write Redis road pair cache: ${(error as Error).message}`,
      );
    }
  }

  private getBaseUrl(): string {
    const configured =
      this.configService?.get<string>('OSRM_BASE_URL') ??
      process.env.OSRM_BASE_URL ??
      DEFAULT_OSRM_BASE_URL;
    const trimmed = configured.trim();
    return (trimmed.length > 0 ? trimmed : DEFAULT_OSRM_BASE_URL).replace(
      /\/+$/,
      '',
    );
  }

  private async fetchAndCacheRoute(
    cacheKey: string,
    waypoints: readonly GeoPoint[],
  ): Promise<ComputedRouteResult> {
    const coordStr = waypoints.map((p) => `${p.lng},${p.lat}`).join(';');
    const url =
      `${this.getBaseUrl()}/route/v1/driving/${coordStr}` +
      '?overview=full&geometries=geojson&steps=false&continue_straight=default';

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), OSRM_TIMEOUT_MS);

    try {
      const response = await fetch(url, {
        method: 'GET',
        signal: controller.signal,
        headers: {
          Accept: 'application/json',
        },
      });

      if (!response.ok) {
        this.logger.warn(
          `OSRM returned HTTP ${response.status} for ${waypoints.length} waypoints`,
        );
        return this.buildFallbackRoute(waypoints);
      }

      const payload = (await response.json()) as OsrmRouteApiResponse;
      if (
        payload?.code !== 'Ok' ||
        !Array.isArray(payload.routes) ||
        payload.routes.length === 0
      ) {
        this.logger.warn(
          `OSRM returned non-Ok payload (${payload?.code ?? 'unknown'})`,
        );
        return this.buildFallbackRoute(waypoints);
      }

      const primary = payload.routes[0];
      const rawCoords = primary?.geometry?.coordinates;
      if (!Array.isArray(rawCoords) || rawCoords.length < 2) {
        return this.buildFallbackRoute(waypoints);
      }

      const points: GeoPoint[] = [];
      for (const pair of rawCoords) {
        if (!Array.isArray(pair) || pair.length < 2) continue;
        const point: GeoPoint = {
          lng: Number(pair[0]),
          lat: Number(pair[1]),
        };
        if (isValidGeoPoint(point)) {
          points.push(point);
        }
      }

      if (points.length < 2) {
        return this.buildFallbackRoute(waypoints);
      }

      const distanceMeters = Math.max(
        0,
        Math.round(Number(primary.distance ?? 0)),
      );
      const durationSeconds = Math.max(
        0,
        Math.round(Number(primary.duration ?? 0)),
      );

      const result: ComputedRouteResult = {
        encodedPolyline: encodePolyline(points),
        coordinates: points.map((p) => ({
          latitude: p.lat,
          longitude: p.lng,
        })),
        waypoints: waypoints.map((p) => ({
          latitude: p.lat,
          longitude: p.lng,
        })),
        distanceMeters,
        durationSeconds,
        isRoadRoute: true,
        source: 'osrm',
      };

      // Never cache fallback straight lines; only cache genuine OSRM road geometry.
      this.writeL1Cache(cacheKey, result);
      await this.writeRedisCache(cacheKey, result);
      return result;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      this.logger.warn(`OSRM road route fetch failed: ${message}`);
      return this.buildFallbackRoute(waypoints);
    } finally {
      clearTimeout(timer);
    }
  }

  private buildFallbackRoute(
    waypoints: readonly GeoPoint[],
  ): ComputedRouteResult {
    const distanceMeters = Math.round(
      this.computeTotalStraightKm(waypoints) * 1000,
    );
    return {
      encodedPolyline: encodePolyline(waypoints),
      coordinates: waypoints.map((p) => ({
        latitude: p.lat,
        longitude: p.lng,
      })),
      waypoints: waypoints.map((p) => ({
        latitude: p.lat,
        longitude: p.lng,
      })),
      distanceMeters,
      durationSeconds: 0,
      isRoadRoute: false,
      source: 'fallback',
    };
  }

  private computeTotalStraightKm(waypoints: readonly GeoPoint[]): number {
    let total = 0;
    for (let i = 1; i < waypoints.length; i++) {
      total += haversineKm(waypoints[i - 1], waypoints[i]);
    }
    return total;
  }

  private readL1Cache(cacheKey: string): ComputedRouteResult | null {
    const hit = this.l1Cache.get(cacheKey);
    if (!hit) return null;
    if (Date.now() >= hit.expiresAt) {
      this.l1Cache.delete(cacheKey);
      return null;
    }
    // Refresh insertion order for LRU eviction.
    this.l1Cache.delete(cacheKey);
    this.l1Cache.set(cacheKey, hit);
    return hit.value;
  }

  private writeL1Cache(cacheKey: string, value: ComputedRouteResult): void {
    if (this.l1Cache.size >= MAX_L1_CACHE_ENTRIES) {
      const oldest = this.l1Cache.keys().next();
      if (!oldest.done) this.l1Cache.delete(oldest.value);
    }
    this.l1Cache.set(cacheKey, {
      value,
      expiresAt: Date.now() + ROUTE_CACHE_TTL_SECONDS * 1000,
    });
  }

  private async readRedisCache(
    cacheKey: string,
  ): Promise<ComputedRouteResult | null> {
    if (!this.redis) return null;
    try {
      const raw = await this.redis.get(cacheKey);
      if (!raw) return null;
      const parsed = JSON.parse(raw) as ComputedRouteResult;
      if (
        parsed?.isRoadRoute !== true ||
        !parsed.encodedPolyline ||
        !Array.isArray(parsed.coordinates) ||
        parsed.coordinates.length < 2
      ) {
        return null;
      }
      return parsed;
    } catch {
      return null;
    }
  }

  private async writeRedisCache(
    cacheKey: string,
    value: ComputedRouteResult,
  ): Promise<void> {
    if (!this.redis) return;
    try {
      await this.redis.set(
        cacheKey,
        JSON.stringify(value),
        ROUTE_CACHE_TTL_SECONDS,
      );
    } catch (error) {
      this.logger.warn(
        `Failed to write Redis route cache: ${(error as Error).message}`,
      );
    }
  }
}
