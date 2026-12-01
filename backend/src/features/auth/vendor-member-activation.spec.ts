import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { Role } from '@prisma/client';
import { AuthService } from './auth.service';
import { AuthErrors } from '../../common/constants/response.constants';
import { EVENTS } from '../../common/events/event-names';
import { OtpRequestedEvent } from '../../common/events';

describe('AuthService (invited vendor member activation)', () => {
  const makeService = () => {
    const prisma = {
      user: {
        findFirst: jest.fn(),
        update: jest.fn(),
      },
      session: {
        create: jest.fn().mockResolvedValue({ id: 'session-1' }),
      },
    };
    const accessJwt = {
      signAsync: jest.fn().mockResolvedValue('access-token-123'),
    };
    const refreshJwt = {
      signAsync: jest.fn().mockResolvedValue('refresh-token-123'),
    };
    const otpService = {
      deleteOtp: jest.fn().mockResolvedValue(undefined),
      generateOtp: jest.fn().mockResolvedValue('654321'),
      validateOtp: jest.fn().mockResolvedValue(true),
    };
    const eventEmitter = {
      emit: jest.fn(),
    };
    const config = {
      get: jest.fn((key: string) => {
        if (key === 'JWT_REFRESH_EXPIRATION') return '7d';
        return undefined;
      }),
      getOrThrow: jest.fn((key: string) => {
        if (key === 'JWT_REFRESH_EXPIRATION') return '7d';
        if (key === 'JWT_ACCESS_EXPIRATION') return '15m';
        return '7d';
      }),
    };
    const socketService = { disconnectUser: jest.fn() };
    const redis = { set: jest.fn(), get: jest.fn(), del: jest.fn() };
    const driverTracking = {};

    const service = new AuthService(
      prisma as any,
      accessJwt as any,
      refreshJwt as any,
      otpService as any,
      eventEmitter as any,
      config as any,
      socketService as any,
      redis as any,
      driverTracking as any,
    );

    return { service, prisma, otpService, eventEmitter };
  };

  it('sends an email verification code for an invited unverified vendor member', async () => {
    const { service, prisma, otpService, eventEmitter } = makeService();
    prisma.user.findFirst.mockResolvedValue({
      id: 'user-1',
      email: 'staff@store.com',
      role: Role.VENDOR_MEMBER,
      isBanned: false,
      isEmailVerified: false,
      password: null,
      vendorMemberships: [{ id: 'vm-1' }],
    });

    await service.requestVendorMemberActivation({ email: 'Staff@Store.com' });

    expect(otpService.deleteOtp).toHaveBeenCalledWith(
      'staff@store.com',
      'VERIFICATION',
    );
    expect(otpService.generateOtp).toHaveBeenCalledWith(
      'staff@store.com',
      'VERIFICATION',
    );
    expect(eventEmitter.emit).toHaveBeenCalledWith(
      EVENTS.AUTH_OTP_REQUESTED,
      new OtpRequestedEvent('staff@store.com', '654321', 'EMAIL', 'VERIFICATION'),
    );
  });

  it('rejects activation request when email has not been added to any store', async () => {
    const { service, prisma } = makeService();
    prisma.user.findFirst.mockResolvedValue(null);

    await expect(
      service.requestVendorMemberActivation({ email: 'random@user.com' }),
    ).rejects.toThrow(new NotFoundException(AuthErrors.VENDOR_INVITE_NOT_FOUND));
  });

  it('rejects activation request when team member account is already active', async () => {
    const { service, prisma } = makeService();
    prisma.user.findFirst.mockResolvedValue({
      id: 'user-1',
      email: 'staff@store.com',
      role: Role.VENDOR_MEMBER,
      isBanned: false,
      isEmailVerified: true,
      password: 'hashed-password',
      vendorMemberships: [{ id: 'vm-1' }],
    });

    await expect(
      service.requestVendorMemberActivation({ email: 'staff@store.com' }),
    ).rejects.toThrow(
      new ConflictException(AuthErrors.VENDOR_ACCOUNT_ALREADY_ACTIVE),
    );
  });

  it('verifies OTP, sets name & password, marks email verified, and returns session tokens', async () => {
    const { service, prisma, otpService } = makeService();
    prisma.user.findFirst.mockResolvedValue({
      id: 'user-1',
      email: 'staff@store.com',
      role: Role.VENDOR_MEMBER,
      isBanned: false,
      isEmailVerified: false,
      password: null,
      vendorMemberships: [{ id: 'vm-1', vendorId: 'v-1', role: 'STAFF' }],
    });
    prisma.user.update.mockResolvedValue({
      id: 'user-1',
      email: 'staff@store.com',
      name: 'Ahmed Hassan',
      role: Role.VENDOR_MEMBER,
      isEmailVerified: true,
      password: 'hashed-value',
      vendorMemberships: [{ id: 'vm-1', vendorId: 'v-1', role: 'STAFF' }],
    });

    const result = await service.completeVendorMemberActivation({
      email: 'staff@store.com',
      code: '654321',
      name: '  Ahmed Hassan  ',
      password: 'secret123',
    });

    expect(otpService.validateOtp).toHaveBeenCalledWith(
      'staff@store.com',
      '654321',
      'VERIFICATION',
    );
    expect(prisma.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'user-1' },
        data: expect.objectContaining({
          name: 'Ahmed Hassan',
          isEmailVerified: true,
          password: expect.any(String),
        }),
      }),
    );
    expect(result.access_token).toBe('access-token-123');
    expect(result.refresh_token).toBe('refresh-token-123');
    expect(result.user.password).toBeUndefined();
    expect(result.user.vendorMemberships).toHaveLength(1);
  });

  it('rejects complete activation when OTP code is invalid', async () => {
    const { service, prisma, otpService } = makeService();
    prisma.user.findFirst.mockResolvedValue({
      id: 'user-1',
      email: 'staff@store.com',
      role: Role.VENDOR_MEMBER,
      isBanned: false,
      isEmailVerified: false,
      password: null,
      vendorMemberships: [{ id: 'vm-1', vendorId: 'v-1', role: 'STAFF' }],
    });
    otpService.validateOtp.mockResolvedValue(false);

    await expect(
      service.completeVendorMemberActivation({
        email: 'staff@store.com',
        code: '000000',
        name: 'Ahmed',
        password: 'secret123',
      }),
    ).rejects.toThrow(new BadRequestException(AuthErrors.OTP_INVALID));
  });

  it('returns UNVERIFIED when an unactivated invited member tries password login', async () => {
    const { service, prisma } = makeService();
    prisma.user.findFirst.mockResolvedValue({
      id: 'user-1',
      email: 'staff@store.com',
      role: Role.VENDOR_MEMBER,
      isBanned: false,
      isEmailVerified: false,
      password: null,
    });

    await expect(
      service.login({
        email: 'staff@store.com',
        password: 'anypassword',
        app: 'vendor',
      }),
    ).rejects.toThrow(new ForbiddenException(AuthErrors.UNVERIFIED));
  });
});
