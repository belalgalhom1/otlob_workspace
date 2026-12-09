import {
  BadRequestException,
  ForbiddenException,
  Global,
  Module,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { Test } from '@nestjs/testing';
import { DriverStatus, Role } from '@prisma/client';
import { EVENTS } from '../../common/events/event-names';
import { DriverApprovedEvent } from '../../common/events';
import * as bcrypt from 'bcrypt';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import {
  JWT_ACCESS_SERVICE,
  JWT_REFRESH_SERVICE,
} from '../../common/constants/jwt.constants';
import {
  AuthErrors,
  CommonErrors,
  DriverErrors,
  ValidationErrors,
} from '../../common/constants/response.constants';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { SocketService } from '../../infrastructure/socket/socket.service';
import { DriverAdminService } from '../drivers/driver-admin.service';
import { DriverTrackingService } from '../location/driver-tracking.service';
import { OtpService } from '../otp/otp.service';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import { ChangePasswordDto } from '../users/dto/user.dto';
import { AuthModule } from './auth.module';
import { AuthSessionService } from './auth-session.service';
import { AuthService } from './auth.service';
import { SessionRevocationService } from './session-revocation.service';
import { SocialAuthService } from './social-auth.service';

describe('Auth & Session Hardening Regressions', () => {
  const buildRedisMock = () => {
    const store = new Map<string, string>();
    const counters = new Map<string, number>();
    return {
      store,
      counters,
      redis: {
        get: jest.fn(async (k: string) => store.get(k) ?? null),
        set: jest.fn(async (k: string, v: string) => {
          store.set(k, v);
        }),
        del: jest.fn(async (k: string) => {
          store.delete(k);
          counters.delete(k);
          return 1;
        }),
        incr: jest.fn(async (k: string) => {
          const next = (counters.get(k) ?? 0) + 1;
          counters.set(k, next);
          return next;
        }),
        expire: jest.fn().mockResolvedValue(1),
        incrementWindow: jest.fn(async (k: string) => {
          const next = (counters.get(k) ?? 0) + 1;
          counters.set(k, next);
          return next;
        }),
      },
    };
  };

  const buildAuthService = (overrides?: {
    configMap?: Record<string, string | undefined>;
    redis?: any;
    otpService?: any;
    prisma?: any;
  }) => {
    const { redis } = buildRedisMock();
    const configMap: Record<string, string | undefined> = {
      JWT_ACCESS_EXPIRATION: '15m',
      JWT_REFRESH_EXPIRATION: '7d',
      JWT_ACCESS_SECRET: 'test-access-secret',
      JWT_REFRESH_SECRET: 'test-refresh-secret',
      ...(overrides?.configMap ?? {}),
    };

    const prisma: any = overrides?.prisma ?? {
      user: {
        findUnique: jest.fn(),
        findFirst: jest.fn(),
        update: jest.fn(),
      },
      driver: {
        findUnique: jest.fn().mockResolvedValue(null),
      },
      session: {
        findUnique: jest.fn(),
        create: jest.fn(),
        update: jest.fn(),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        deleteMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      device: {
        deleteMany: jest.fn(),
      },
      $transaction: jest.fn(async (arg: any) =>
        typeof arg === 'function' ? arg(prisma) : Promise.all(arg),
      ),
    };

    const accessJwt: any = {
      signAsync: jest.fn().mockResolvedValue('signed-access-jwt'),
    };
    const refreshJwt: any = {
      signAsync: jest.fn().mockResolvedValue('signed-refresh-jwt'),
    };
    const otpService: any = overrides?.otpService ?? {
      generateOtp: jest.fn().mockResolvedValue('123456'),
      validateOtp: jest.fn().mockResolvedValue(true),
      peekOtp: jest.fn().mockResolvedValue(true),
      deleteOtp: jest.fn().mockResolvedValue(undefined),
      enforceGenerationRateLimit: jest.fn().mockResolvedValue(undefined),
    };
    const eventEmitter: any = { emit: jest.fn() };
    const config: any = {
      get: jest.fn((key: string) => configMap[key]),
      getOrThrow: jest.fn((key: string) => {
        const val = configMap[key];
        if (val === undefined) throw new Error(`Missing config ${key}`);
        return val;
      }),
    };
    const socketService: any = {
      disconnectUser: jest.fn().mockResolvedValue(undefined),
      disconnectSession: jest.fn().mockResolvedValue(undefined),
    };
    const driverTracking: any = {
      evictDriverPresence: jest.fn().mockResolvedValue(undefined),
    };

    const service = new AuthService(
      prisma,
      accessJwt,
      refreshJwt,
      otpService,
      eventEmitter,
      config,
      socketService,
      overrides?.redis ?? redis,
      driverTracking,
    );

    return {
      service,
      prisma,
      otpService,
      eventEmitter,
      redis: overrides?.redis ?? redis,
    };
  };

  describe('OtpService HMAC & generation quota safety', () => {
    it('uses HMAC-SHA256 when JWT_ACCESS_SECRET is set and varies hash by secret', async () => {
      const a = buildRedisMock();
      const b = buildRedisMock();
      const settings: any = {
        getSettings: jest.fn().mockResolvedValue({ otpExpirySeconds: 300 }),
      };

      const otpA = new OtpService(a.redis as any, settings, {
        get: jest.fn(() => 'secret-alpha'),
      } as any);
      const otpB = new OtpService(b.redis as any, settings, {
        get: jest.fn(() => 'secret-beta'),
      } as any);

      jest.spyOn(require('crypto'), 'randomInt').mockReturnValue(424242);

      try {
        const codeA = await otpA.generateOtp(
          'user@example.com',
          'VERIFICATION',
        );
        const codeB = await otpB.generateOtp(
          'user@example.com',
          'VERIFICATION',
        );
        expect(codeA).toBe('424242');
        expect(codeB).toBe('424242');

        const hashA = a.store.get('otp:verification:user@example.com');
        const hashB = b.store.get('otp:verification:user@example.com');
        expect(hashA).toMatch(/^hmac256:[a-f0-9]{64}$/);
        expect(hashB).toMatch(/^hmac256:[a-f0-9]{64}$/);
        expect(hashA).not.toBe(hashB);

        await expect(
          otpA.validateOtp('user@example.com', '424242', 'VERIFICATION'),
        ).resolves.toBe(true);
      } finally {
        jest.restoreAllMocks();
      }
    });

    it('throws TOO_MANY_REQUESTS when generation quota is exceeded without invalidating the live OTP', async () => {
      const { redis } = buildRedisMock();
      const settings: any = {
        getSettings: jest.fn().mockResolvedValue({ otpExpirySeconds: 300 }),
      };
      const otpService = new OtpService(redis as any, settings, {
        get: jest.fn(() => 'secret-alpha'),
      } as any);

      let latestCode = '';
      for (let i = 0; i < 5; i++) {
        latestCode = await otpService.generateOtp(
          'user@example.com',
          'PASSWORD_RESET',
        );
      }

      await expect(
        otpService.generateOtp('user@example.com', 'PASSWORD_RESET'),
      ).rejects.toThrow(CommonErrors.TOO_MANY_REQUESTS);

      await expect(
        otpService.validateOtp(
          'user@example.com',
          latestCode,
          'PASSWORD_RESET',
        ),
      ).resolves.toBe(true);
    });
  });

  describe('AuthService security & SMS/driver/fail-closed checks', () => {
    it('rejects SMS verification and non-email forgotPassword cleanly while rate-limiting unknown forgotPassword emails', async () => {
      const { service, prisma, otpService } = buildAuthService();

      await expect(
        service.requestVerification({
          contact: '+201001234567',
          method: 'SMS',
        }),
      ).rejects.toThrow(
        new BadRequestException(ValidationErrors.METHOD_INVALID),
      );

      await expect(
        service.forgotPassword({ contact: '+201001234567' }),
      ).rejects.toThrow(
        new BadRequestException(ValidationErrors.METHOD_INVALID),
      );

      prisma.user.findUnique.mockResolvedValue(null);
      await service.forgotPassword({ contact: 'Missing@Example.com' });
      expect(otpService.enforceGenerationRateLimit).toHaveBeenCalledWith(
        'missing@example.com',
        'PASSWORD_RESET',
      );
    });

    it('blocks unapproved drivers while preserving REST login and refresh for SUSPENDED drivers (for SuspendedScreen debt settlement)', async () => {
      const { service, prisma } = buildAuthService();
      const passwordHash = await bcrypt.hash('secret123', 4);

      prisma.user.findFirst.mockResolvedValue({
        id: 'u-unapproved',
        email: 'unapproved@example.com',
        password: passwordHash,
        role: Role.DRIVER,
        isBanned: false,
        isEmailVerified: true,
        permissions: [],
        vendorMemberships: [],
        driver: {
          id: 'd-unapproved',
          status: DriverStatus.OFFLINE,
          isApproved: false,
        },
        deletedAt: null,
      });

      await expect(
        service.login({
          email: 'unapproved@example.com',
          password: 'secret123',
          app: 'driver',
        }),
      ).rejects.toThrow(new ForbiddenException(DriverErrors.NOT_APPROVED));

      const rtHash = require('crypto')
        .createHash('sha256')
        .update('raw-refresh')
        .digest('hex');
      prisma.session.findUnique.mockResolvedValue({
        id: 'sess-unapproved',
        userId: 'u-unapproved',
        hashedRt: rtHash,
        expiresAt: new Date(Date.now() + 60_000),
        user: {
          id: 'u-unapproved',
          role: Role.DRIVER,
          isBanned: false,
          isEmailVerified: true,
          permissions: [],
          vendorMemberships: [],
          deletedAt: null,
        },
      });
      prisma.driver.findUnique.mockResolvedValue({
        id: 'd-unapproved',
        status: DriverStatus.OFFLINE,
        isApproved: false,
        avatar: null,
      });

      await expect(
        service.refreshTokens(
          { sub: 'u-unapproved', sid: 'sess-unapproved' },
          'raw-refresh',
        ),
      ).rejects.toThrow(new ForbiddenException(DriverErrors.NOT_APPROVED));

      prisma.user.findFirst.mockResolvedValue({
        id: 'u-drv',
        email: 'drv@example.com',
        password: passwordHash,
        role: Role.DRIVER,
        isBanned: false,
        isEmailVerified: true,
        permissions: [],
        vendorMemberships: [],
        driver: {
          id: 'd-1',
          status: DriverStatus.SUSPENDED,
          isApproved: true,
        },
        deletedAt: null,
      });
      const loginRes = await service.login({
        email: 'drv@example.com',
        password: 'secret123',
        app: 'driver',
      });
      expect(loginRes.access_token).toBe('signed-access-jwt');
      expect((loginRes.user as any).driver?.status).toBe(
        DriverStatus.SUSPENDED,
      );

      prisma.session.findUnique.mockResolvedValue({
        id: 'sess-1',
        userId: 'u-drv',
        hashedRt: rtHash,
        expiresAt: new Date(Date.now() + 60_000),
        user: {
          id: 'u-drv',
          role: Role.DRIVER,
          isBanned: false,
          isEmailVerified: true,
          permissions: [],
          vendorMemberships: [],
          deletedAt: null,
        },
      });
      prisma.driver.findUnique.mockResolvedValue({
        id: 'd-1',
        status: DriverStatus.SUSPENDED,
        isApproved: true,
        avatar: null,
      });
      const refreshRes = await service.refreshTokens(
        { sub: 'u-drv', sid: 'sess-1' },
        'raw-refresh',
      );
      expect(refreshRes.access_token).toBe('signed-access-jwt');
    });

    it('fails closed in verifyGoogleToken and verifyAppleToken when audiences are empty', async () => {
      const { service } = buildAuthService({
        configMap: {
          GOOGLE_CLIENT_IDS: ' , ',
          APPLE_CLIENT_IDS: '',
        },
      });

      await expect(
        (service as any).socialAuth.verifyGoogleToken('fake.google.token'),
      ).rejects.toThrow(
        new UnauthorizedException(AuthErrors.INVALID_GOOGLE_TOKEN),
      );

      await expect(
        (service as any).socialAuth.verifyAppleToken('fake.apple.token'),
      ).rejects.toThrow(
        new UnauthorizedException(AuthErrors.INVALID_APPLE_TOKEN),
      );
    });

    it('returns rotated tokens in refreshTokens even when storing Redis inflight marker throws', async () => {
      const { redis } = buildRedisMock();
      redis.set.mockRejectedValue(new Error('Redis blip'));

      const { service, prisma } = buildAuthService({ redis });
      const rtHash = require('crypto')
        .createHash('sha256')
        .update('valid-refresh-token')
        .digest('hex');

      prisma.session.findUnique.mockResolvedValue({
        id: 'sess-ok',
        userId: 'u-cust',
        hashedRt: rtHash,
        expiresAt: new Date(Date.now() + 60_000),
        user: {
          id: 'u-cust',
          role: Role.CUSTOMER,
          isBanned: false,
          isEmailVerified: true,
          permissions: [],
          vendorMemberships: [],
          driver: null,
          deletedAt: null,
        },
      });

      const res = await service.refreshTokens(
        { sub: 'u-cust', sid: 'sess-ok' },
        'valid-refresh-token',
      );

      expect(res.access_token).toBe('signed-access-jwt');
      expect(res.refresh_token).toBe('signed-refresh-jwt');
    });
  });

  describe('DriverAdminService auth revocation on unapproval', () => {
    it('revokes DB sessions, sets revoked:user marker, and disconnects WS on adminUpdateDriver(isApproved:false), while adminSuspend preserves REST session', async () => {
      const driversRepository: any = {
        findById: jest.fn().mockResolvedValue({
          id: 'drv-1',
          userId: 'u-drv-1',
          status: DriverStatus.ONLINE,
          tier: 'STANDARD',
          isApproved: true,
        }),
        findActiveBreak: jest.fn().mockResolvedValue(null),
        findPendingBreak: jest.fn().mockResolvedValue(null),
        updateStatus: jest
          .fn()
          .mockResolvedValue({ id: 'drv-1', status: DriverStatus.SUSPENDED }),
        update: jest.fn().mockResolvedValue({ id: 'drv-1', isApproved: false }),
      };
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({ role: Role.ADMIN }),
        },
        session: { deleteMany: jest.fn().mockResolvedValue({ count: 2 }) },
        auditLog: { create: jest.fn().mockResolvedValue({}) },
      };
      const driverManagersService: any = {
        assertDriverManaged: jest.fn().mockResolvedValue(undefined),
      };
      const driverTracking: any = {
        evictDriverPresence: jest.fn().mockResolvedValue(undefined),
      };
      const driverBreaksService: any = {};
      const eventEmitter: any = { emit: jest.fn() };
      const { redis } = buildRedisMock();
      const socketService: any = {
        disconnectUser: jest.fn().mockResolvedValue(undefined),
      };
      const config: any = { get: jest.fn(() => '15m') };

      const adminService = new DriverAdminService(
        driversRepository,
        prisma,
        driverManagersService,
        driverTracking,
        driverBreaksService,
        eventEmitter,
        undefined,
        redis as any,
        socketService,
        config,
      );

      await adminService.adminSuspend('drv-1');
      expect(prisma.session.deleteMany).not.toHaveBeenCalled();

      jest.clearAllMocks();
      await adminService.adminUpdateDriver('drv-1', 'admin-1', {
        isApproved: false,
      });
      expect(prisma.session.deleteMany).toHaveBeenCalledWith({
        where: { userId: 'u-drv-1' },
      });
      expect(redis.set).toHaveBeenCalledWith(
        'revoked:user:u-drv-1',
        expect.any(String),
        900,
      );
      expect(socketService.disconnectUser).toHaveBeenCalledWith('u-drv-1');
    });

    it('emits DRIVER_APPROVED only when isApproved transitions from false to true', async () => {
      const driversRepository: any = {
        findById: jest
          .fn()
          .mockResolvedValueOnce({
            id: 'drv-pending',
            userId: 'u-drv-pending',
            status: DriverStatus.OFFLINE,
            tier: 'SILVER',
            isApproved: false,
          })
          .mockResolvedValueOnce({
            id: 'drv-pending',
            userId: 'u-drv-pending',
            status: DriverStatus.OFFLINE,
            tier: 'SILVER',
            isApproved: true,
          })
          .mockResolvedValueOnce({
            id: 'drv-pending',
            userId: 'u-drv-pending',
            status: DriverStatus.OFFLINE,
            tier: 'SILVER',
            isApproved: true,
          }),
        findActiveBreak: jest.fn().mockResolvedValue(null),
        findPendingBreak: jest.fn().mockResolvedValue(null),
        update: jest.fn().mockResolvedValue({ id: 'drv-pending', isApproved: true }),
      };
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({ role: Role.ADMIN }),
        },
        auditLog: { create: jest.fn().mockResolvedValue({}) },
      };
      const eventEmitter: any = { emit: jest.fn() };
      const adminService = new DriverAdminService(
        driversRepository,
        prisma,
        {} as any,
        {} as any,
        {} as any,
        eventEmitter,
        undefined,
        {} as any,
        {} as any,
        { get: jest.fn() } as any,
      );

      await adminService.adminUpdateDriver('drv-pending', 'admin-1', {
        isApproved: true,
      });

      expect(eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.DRIVER_APPROVED,
        expect.objectContaining<Partial<DriverApprovedEvent>>({
          driverId: 'drv-pending',
          driverUserId: 'u-drv-pending',
          approvedByUserId: 'admin-1',
        }),
      );

      eventEmitter.emit.mockClear();
      await adminService.adminUpdateDriver('drv-pending', 'admin-1', {
        isApproved: true,
      });
      expect(eventEmitter.emit).not.toHaveBeenCalledWith(
        EVENTS.DRIVER_APPROVED,
        expect.anything(),
      );
    });
  });

  describe('ChangePasswordDto validation', () => {
    it('rejects newPassword shorter than 6 chars with PASSWORD_WEAK and accepts valid lengths', async () => {
      const weakDto = plainToInstance(ChangePasswordDto, {
        currentPassword: 'oldpassword123',
        newPassword: '123',
      });
      const weakErrors = await validate(weakDto);
      expect(
        weakErrors.some(
          (e) =>
            e.property === 'newPassword' &&
            Object.values(e.constraints ?? {}).includes(
              ValidationErrors.PASSWORD_WEAK,
            ),
        ),
      ).toBe(true);

      const validDto = plainToInstance(ChangePasswordDto, {
        currentPassword: 'oldpassword123',
        newPassword: 'newpassword123',
      });
      await expect(validate(validDto)).resolves.toHaveLength(0);
    });
  });

  describe('AuthModule NestJS DI wiring', () => {
    it('compiles AuthModule and resolves AuthService, AuthSessionService, SocialAuthService, and SessionRevocationService', async () => {
      @Global()
      @Module({
        providers: [
          { provide: PrismaService, useValue: {} },
          { provide: RedisService, useValue: {} },
          { provide: SocketService, useValue: {} },
          { provide: DriverTrackingService, useValue: {} },
          { provide: EventEmitter2, useValue: { emit: jest.fn() } },
          {
            provide: ConfigService,
            useValue: {
              get: jest.fn(),
              getOrThrow: jest.fn(() => 'test-secret'),
            },
          },
          { provide: JWT_ACCESS_SERVICE, useValue: { signAsync: jest.fn() } },
          { provide: JWT_REFRESH_SERVICE, useValue: { signAsync: jest.fn() } },
        ],
        exports: [
          PrismaService,
          RedisService,
          SocketService,
          DriverTrackingService,
          EventEmitter2,
          ConfigService,
          JWT_ACCESS_SERVICE,
          JWT_REFRESH_SERVICE,
        ],
      })
      class MockGlobalInfraModule {}

      const moduleRef = await Test.createTestingModule({
        imports: [MockGlobalInfraModule, AuthModule],
      })
        .overrideProvider(PlatformSettingsService)
        .useValue({})
        .compile();

      expect(moduleRef.get(AuthService)).toBeInstanceOf(AuthService);
      expect(moduleRef.get(AuthSessionService)).toBeInstanceOf(
        AuthSessionService,
      );
      expect(moduleRef.get(SocialAuthService)).toBeInstanceOf(
        SocialAuthService,
      );
      expect(moduleRef.get(SessionRevocationService)).toBeInstanceOf(
        SessionRevocationService,
      );

      await moduleRef.close();
    });
  });
});
