import { BadRequestException } from '@nestjs/common';
import { PlatformSetting } from '@prisma/client';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { EVENTS } from '../../common/events/event-names';
import { DeliveryFeeCalculator } from './delivery-fee.calculator';
import { UpdatePlatformSettingsDto } from './dto/platform-settings.dto';
import { PlatformSettingsService } from './platform-settings.service';

function makeSettings(
  overrides: Partial<PlatformSetting> = {},
): PlatformSetting {
  return {
    id: 'default',
    updatedAt: new Date(),
    baseDeliveryFee: 15,
    pricePerKm: 5,
    minOrderKm: 2,
    minDistanceFixedPrice: 18,
    maxDeliveryFee: 100,
    minDeliveryFee: 0,
    driverShiftsEnabled: false,
    goldTierBonusPerOrder: 0,
    bronzeTierDeductionAmount: 0,
    bronzeSupervisorDeductionAmount: 0,
    pricePerKmBicycle: 3,
    minDeliveryFeeBicycle: 12,
    maxDeliveryFeeBicycle: 40,
    pricePerKmMotorcycle: 5.5,
    minDeliveryFeeMotorcycle: 20,
    maxDeliveryFeeMotorcycle: 80,
    pricePerKmCar: 8,
    minDeliveryFeeCar: 30,
    maxDeliveryFeeCar: 120,
    pricePerKmMinibus: 9,
    minDeliveryFeeMinibus: 35,
    maxDeliveryFeeMinibus: 140,
    pricePerKmTukTuk: 4,
    minDeliveryFeeTukTuk: 15,
    maxDeliveryFeeTukTuk: 65,
    pricePerKmMotorTricycle: 4.5,
    minDeliveryFeeMotorTricycle: 18,
    maxDeliveryFeeMotorTricycle: 70,
    pricePerKmQuarterTruck: 10,
    minDeliveryFeeQuarterTruck: 40,
    maxDeliveryFeeQuarterTruck: 150,
    pricePerKmHalfTruck: 14,
    minDeliveryFeeHalfTruck: 60,
    maxDeliveryFeeHalfTruck: 250,
    batchedDeliveryCommissionRate: 40,
    batchedDriverManagerCommissionRate: 10,
    stackedOrderDriverPercentage: 50,
    multiVendorDeliveryCommissionRate: 20,
    multiVendorDriverManagerCommissionRate: 10,
    multiVendorDriverPercentage: 70,
    maxMultiVendorVendors: 5,
    ...overrides,
  } as PlatformSetting;
}

describe('PlatformSettings & DeliveryFeeCalculator', () => {
  describe('DeliveryFeeCalculator', () => {
    const calculator = new DeliveryFeeCalculator();

    it('calculates base + perKm, zone override, and short-trip fixed fee', () => {
      const s = makeSettings();

      expect(calculator.calculateDeliveryFee(s, { distanceKm: 5 })).toBe(40); // 15 + 5*5

      expect(
        calculator.calculateDeliveryFee(s, {
          distanceKm: 5,
          zoneBaseDeliveryFeeOverride: 25,
        }),
      ).toBe(50); // 25 + 5*5

      expect(calculator.calculateDeliveryFee(s, { distanceKm: 1.2 })).toBe(18); // below minOrderKm=2 -> minDistanceFixedPrice=18
    });

    it('adds flat goldTierBonusPerOrder to total delivery cost (not per km) regardless of shifts or service type', () => {
      const s = makeSettings({
        driverShiftsEnabled: false,
        goldTierBonusPerOrder: 5,
      });

      // Short trip below minOrderKm=2 -> minDistanceFixedPrice (18) + flat goldTierBonusPerOrder (5) = 23
      expect(
        calculator.calculateDeliveryFee(s, {
          distanceKm: 1,
          isStandardOrder: true,
        }),
      ).toBe(23);

      // 4km standard trip -> base (15 + 4*5 = 35) + flat goldTierBonusPerOrder (5) = 40
      expect(
        calculator.calculateDeliveryFee(s, {
          distanceKm: 4,
          isStandardOrder: true,
        }),
      ).toBe(40);

      // 4km Ride/Custom trip (shifts on) -> identical flat addition: 35 + 5 = 40
      expect(
        calculator.calculateDeliveryFee(
          makeSettings({ driverShiftsEnabled: true, goldTierBonusPerOrder: 5 }),
          {
            distanceKm: 4,
            isStandardOrder: false,
          },
        ),
      ).toBe(40);
    });

    it('applies vehicle min/max clamp and global minDeliveryFee floor last', () => {
      const s = makeSettings({ minDeliveryFee: 22 });

      // Motorcycle min=20 raises short-trip 18 -> 20, then global floor 22 raises -> 22
      expect(
        calculator.calculateDeliveryFee(s, {
          distanceKm: 1,
          vehicleType: 'motorcycle',
        }),
      ).toBe(22);

      // Bicycle max=40 clamps 15 + 10*5 = 65 -> 40
      expect(
        calculator.calculateDeliveryFee(s, {
          distanceKm: 10,
          vehicleType: 'BICYCLE',
        }),
      ).toBe(40);
    });

    it('looks up per-km vehicle rates data-driven and returns null for unknown vehicles', () => {
      const s = makeSettings();
      expect(calculator.getVehiclePerKm(s, 'motor_tricycle')).toBe(4.5);
      expect(calculator.getVehiclePerKm(s, 'MINIBUS')).toBe(9);
      expect(calculator.getVehiclePerKm(s, 'TUK_TUK')).toBe(4);
      expect(calculator.getVehiclePerKm(s, 'QUARTER_TRUCK')).toBe(10);
      expect(calculator.getVehiclePerKm(s, 'HALF_TRUCK')).toBe(14);
      expect(calculator.getVehiclePerKm(s, 'VAN')).toBeNull();
      expect(calculator.getVehiclePerKm(s, 'TRUCK')).toBeNull();
      expect(calculator.getVehiclePerKm(s, 'helicopter')).toBeNull();
    });

    it('Option 1: calculateGroupDeliveryFee calculates independent distance fees for multi-stops and applies bundle discount', () => {
      const s = makeSettings({
        minDeliveryFee: 15,
        multiVendorDeliveryDiscountPercent: 20,
      });

      // Single-stop: distance 5km -> base 15 + 5*5 = 40 (undiscounted)
      expect(calculator.calculateGroupDeliveryFee(s, [5])).toBe(40);

      // Multi-stop (combined): stop 1 (5km -> 40) + stop 2 (3km -> 30) = 70
      // 70 * (1 - 0.20) = 56
      expect(calculator.calculateGroupDeliveryFee(s, [5, 3])).toBe(56);

      // Floors at minDeliveryFee: 2 very short stops (18 + 18 = 36 * 0.8 = 28.8 -> 29)
      expect(calculator.calculateGroupDeliveryFee(s, [1.2, 1.2])).toBe(29);

      // Breakdown exposes rawFee, finalFee, discountPercent, and exact discountAmount
      expect(calculator.calculateGroupDeliveryFeeBreakdown(s, [5])).toEqual({
        rawFee: 40,
        finalFee: 40,
        discountPercent: 0,
        discountAmount: 0,
      });
      expect(calculator.calculateGroupDeliveryFeeBreakdown(s, [5, 3])).toEqual({
        rawFee: 70,
        finalFee: 56,
        discountPercent: 20,
        discountAmount: 14,
      });
    });
  });

  describe('PlatformSettingsService', () => {
    it('maps scalar fields, balances commission trios, invalidates cache, and emits SETTINGS_UPDATED', async () => {
      const current = makeSettings();
      const upsert = jest.fn(({ update }) =>
        Promise.resolve({
          ...current,
          ...update,
        }),
      );
      const cache = {
        get: jest.fn(),
        set: jest.fn(),
        del: jest.fn().mockResolvedValue(undefined),
      };
      const eventEmitter = { emit: jest.fn() };

      const service = new PlatformSettingsService(
        {
          platformSetting: {
            findUnique: jest.fn().mockResolvedValue(current),
            upsert,
          },
        } as any,
        { upload: jest.fn(), delete: jest.fn() } as any,
        eventEmitter as any,
        cache as any,
        new DeliveryFeeCalculator(),
      );

      await service.updateSettings({
        baseDeliveryFee: 20,
        batchedDeliveryCommissionRate: 30, // + manager 10 => driver auto-set to 60
        multiVendorDriverPercentage: 65, // + manager 10 => platform auto-set to 25
        // Attempted injection of upload-managed field must be ignored
        homeCoverUrl: 'https://evil.example/hijack.png',
      } as any);

      expect(upsert).toHaveBeenCalledWith({
        where: { id: 'default' },
        create: expect.objectContaining({
          id: 'default',
          baseDeliveryFee: 20,
        }),
        update: expect.objectContaining({
          baseDeliveryFee: 20,
          batchedDeliveryCommissionRate: 30,
          stackedOrderDriverPercentage: 60,
          multiVendorDriverPercentage: 65,
          multiVendorDeliveryCommissionRate: 25,
        }),
      });
      const updateArg = upsert.mock.calls[0][0].update;
      expect(updateArg.homeCoverUrl).toBeUndefined();
      expect(cache.del).toHaveBeenCalledWith('platform_settings');
      expect(eventEmitter.emit).toHaveBeenCalledWith(EVENTS.SETTINGS_UPDATED);
    });

    it('throws BadRequestException when uploading an icon for an unknown vehicle type', async () => {
      const storage = { upload: jest.fn(), delete: jest.fn() };
      const service = new PlatformSettingsService(
        { platformSetting: {} } as any,
        storage as any,
        { emit: jest.fn() } as any,
        { del: jest.fn() } as any,
      );

      await expect(
        service.uploadVehicleIcon('spaceship', {} as any),
      ).rejects.toThrow(BadRequestException);
      expect(storage.upload).not.toHaveBeenCalled();
    });

    it('validates ranking score thresholds and rejects gold <= silver', async () => {
      const current = makeSettings({
        driverRankingGoldThreshold: 95,
        driverRankingSilverThreshold: 85,
      });
      const upsert = jest.fn().mockImplementation(({ update }) => ({
        ...current,
        ...update,
      }));
      const service = new PlatformSettingsService(
        {
          platformSetting: {
            findUnique: jest.fn().mockResolvedValue(current),
            upsert,
          },
        } as any,
        { upload: jest.fn(), delete: jest.fn() } as any,
        { emit: jest.fn() } as any,
        { del: jest.fn() } as any,
        new DeliveryFeeCalculator(),
      );

      // Successfully updates when gold > silver
      await service.updateSettings({
        driverRankingGoldThreshold: 90,
        driverRankingSilverThreshold: 75,
      });
      expect(upsert).toHaveBeenCalledWith(
        expect.objectContaining({
          update: expect.objectContaining({
            driverRankingGoldThreshold: 90,
            driverRankingSilverThreshold: 75,
          }),
        }),
      );

      // Throws BadRequestException when gold <= silver
      await expect(
        service.updateSettings({
          driverRankingGoldThreshold: 80,
          driverRankingSilverThreshold: 85,
        }),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.updateSettings({
          driverRankingGoldThreshold: 85,
          driverRankingSilverThreshold: 85,
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('exposes maxMultiVendorVendors in getPublicSettings and validates 1..20 bounds in DTO', async () => {
      const s = makeSettings({
        maxMultiVendorVendors: 3,
        driverLocationFreshnessTtlSecs: 90,
      });
      const service = new PlatformSettingsService(
        {
          platformSetting: {
            findUnique: jest.fn().mockResolvedValue(s),
          },
        } as any,
        { upload: jest.fn(), delete: jest.fn() } as any,
        { emit: jest.fn() } as any,
        { get: jest.fn().mockResolvedValue(null), set: jest.fn() } as any,
      );

      const pub = await service.getPublicSettings();
      expect(pub.maxMultiVendorVendors).toBe(3);
      expect(pub.driverLocationFreshnessTtlSecs).toBe(90);

      expect(
        await validate(
          plainToInstance(UpdatePlatformSettingsDto, {
            maxMultiVendorVendors: 3,
          }),
        ),
      ).toHaveLength(0);
      expect(
        await validate(
          plainToInstance(UpdatePlatformSettingsDto, {
            maxMultiVendorVendors: 1,
          }),
        ),
      ).toHaveLength(0);
      expect(
        await validate(
          plainToInstance(UpdatePlatformSettingsDto, {
            maxMultiVendorVendors: 0,
          }),
        ),
      ).not.toHaveLength(0);
      expect(
        await validate(
          plainToInstance(UpdatePlatformSettingsDto, {
            maxMultiVendorVendors: 21,
          }),
        ),
      ).not.toHaveLength(0);
      expect(
        await validate(
          plainToInstance(UpdatePlatformSettingsDto, {
            driverLocationPrecisionMeters: 0,
          }),
        ),
      ).toHaveLength(0);
    });

    it('rejects non-integer or out-of-bounds dispatch/geo settings in DTO and rejects driverSearchRadiusMaxKm < driverSearchRadiusKm', async () => {
      // Floats on Prisma Int columns must be rejected at DTO validation before hitting Prisma
      for (const badPayload of [
        { driverSearchMaxAttempts: 5.5 },
        { driverSearchGeoCandidateLimit: 200.5 },
        { driverLocationFreshnessTtlSecs: 30.5 },
        { driverLocationPrecisionMeters: 50.5 },
        // Out-of-bounds DoS / operational hazards
        { driverSearchGeoCandidateLimit: 50000 },
        { driverSearchGeoCandidateLimit: 5 },
        { driverLocationFreshnessTtlSecs: 5 },
        { driverAcceptTimeoutSecs: 2 },
        { maxDispatchBatchSize: 25 },
        { driverLocationPrecisionMeters: 10000 },
        { driverSearchMaxAttempts: 100 },
      ]) {
        const errors = await validate(
          plainToInstance(UpdatePlatformSettingsDto, badPayload),
        );
        expect(errors.length).toBeGreaterThan(0);
      }

      // Valid enterprise bounds pass DTO validation
      expect(
        await validate(
          plainToInstance(UpdatePlatformSettingsDto, {
            driverSearchRadiusKm: 5,
            driverSearchRadiusStepKm: 2.5,
            driverSearchRadiusMaxKm: 20,
            driverSearchMaxAttempts: 5,
            driverSearchGeoCandidateLimit: 200,
            driverLocationFreshnessTtlSecs: 30,
            driverLocationPrecisionMeters: 100,
            driverAcceptTimeoutSecs: 30,
            maxDispatchBatchSize: 20,
            dispatchHandoffDedupeTtlSecs: 300,
          }),
        ),
      ).toHaveLength(0);

      // Cross-field guard: driverSearchRadiusMaxKm < driverSearchRadiusKm rejected
      const current = makeSettings({
        driverSearchRadiusKm: 5,
        driverSearchRadiusMaxKm: 15,
      });
      const service = new PlatformSettingsService(
        {
          platformSetting: {
            findUnique: jest.fn().mockResolvedValue(current),
            upsert: jest.fn(),
          },
        } as any,
        { upload: jest.fn(), delete: jest.fn() } as any,
        { emit: jest.fn() } as any,
        { del: jest.fn() } as any,
        new DeliveryFeeCalculator(),
      );

      await expect(
        service.updateSettings({
          driverSearchRadiusKm: 12,
          driverSearchRadiusMaxKm: 8,
        }),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.updateSettings({
          driverSearchRadiusKm: 20, // exceeds existing max (15)
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('enforces per-app version & storeUrl checks and blocks outdated versions whenever forceUpdate is enabled', async () => {
      const settings = makeSettings({
        isMaintenanceMode: false,
        androidMinVersion: '1.0.0',
        androidLatestVersion: '1.1.0',
        androidForceUpdate: true,
        androidStoreUrl:
          'https://play.google.com/store/apps/details?id=com.otlob.customer',
        driverAndroidMinVersion: '1.0.0',
        driverAndroidLatestVersion: '1.2.0',
        driverAndroidForceUpdate: false,
        driverAndroidStoreUrl:
          'https://play.google.com/store/apps/details?id=com.otlob.driver',
        vendorAndroidMinVersion: '2.0.0',
        vendorAndroidLatestVersion: '2.0.0',
        vendorAndroidForceUpdate: true,
        vendorAndroidStoreUrl:
          'https://play.google.com/store/apps/details?id=com.otlob.vendor',
      });

      const service = new PlatformSettingsService(
        {
          platformSetting: {
            findUnique: jest.fn().mockResolvedValue(settings),
          },
        } as any,
        { upload: jest.fn(), delete: jest.fn() } as any,
        { emit: jest.fn() } as any,
        { get: jest.fn().mockResolvedValue(null), set: jest.fn() } as any,
        new DeliveryFeeCalculator(),
      );

      // Customer app on 1.0.0: latestVersion bumped to 1.1.0 with forceUpdate=true -> mustUpdate=true!
      const custOutdated = await service.checkAppVersion({
        appType: 'customer',
        platform: 'android',
        version: '1.0.0',
      });
      expect(custOutdated.mustUpdate).toBe(true);
      expect(custOutdated.shouldUpdate).toBe(true);
      expect(custOutdated.storeUrl).toBe(
        'https://play.google.com/store/apps/details?id=com.otlob.customer',
      );

      // Customer app already on 1.1.0 -> allowed even with forceUpdate=true
      const custCurrent = await service.checkAppVersion({
        appType: 'customer',
        platform: 'android',
        version: '1.1.0+4',
      });
      expect(custCurrent.mustUpdate).toBe(false);
      expect(custCurrent.shouldUpdate).toBe(false);

      // Driver app on 1.0.0: latestVersion=1.2.0 with forceUpdate=false -> optional update only
      const driverOptional = await service.checkAppVersion({
        appType: 'driver',
        platform: 'android',
        version: '1.0.0',
      });
      expect(driverOptional.mustUpdate).toBe(false);
      expect(driverOptional.shouldUpdate).toBe(true);
      expect(driverOptional.storeUrl).toBe(
        'https://play.google.com/store/apps/details?id=com.otlob.driver',
      );

      // Vendor app on 1.5.0: minVersion=2.0.0 with forceUpdate=true -> blocked with vendor store URL
      const vendorOutdated = await service.checkAppVersion({
        appType: 'vendor',
        platform: 'android',
        version: '1.5.0',
      });
      expect(vendorOutdated.mustUpdate).toBe(true);
      expect(vendorOutdated.storeUrl).toBe(
        'https://play.google.com/store/apps/details?id=com.otlob.vendor',
      );

      // Empty store URL strings transform cleanly to null and pass DTO validation
      const dto = plainToInstance(UpdatePlatformSettingsDto, {
        driverAndroidStoreUrl: '',
        vendorAndroidStoreUrl:
          'https://play.google.com/store/apps/details?id=com.otlob.vendor',
      });
      expect(dto.driverAndroidStoreUrl).toBeNull();
      expect(await validate(dto)).toHaveLength(0);
    });
  });
});
