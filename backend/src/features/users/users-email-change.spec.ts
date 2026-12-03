import {
  BadRequestException,
  ConflictException,
  UnauthorizedException,
} from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { UsersService } from './users.service';
import { MailListener } from '../../common/listeners/mail.listener';
import {
  EVENTS,
  EmailChangedAlertEvent,
  OtpRequestedEvent,
} from '../../common/events';
import {
  AuthErrors,
  UserErrors,
  ValidationErrors,
} from '../../common/constants/response.constants';

describe('UsersService verified email-change flow + Google auto-unlink', () => {
  const buildService = () => {
    const tx: any = {
      user: {
        findUnique: jest.fn(),
        findFirst: jest.fn(),
        update: jest.fn(),
      },
      account: {
        deleteMany: jest.fn(),
        findMany: jest.fn(),
      },
    };

    const prisma: any = {
      user: {
        findUnique: jest.fn(),
        findFirst: jest.fn(),
        update: jest.fn(),
      },
      $transaction: jest.fn(async (cb: (client: any) => Promise<any>) => cb(tx)),
    };

    const redisStore = new Map<string, string>();
    const redis: any = {
      get: jest.fn(async (key: string) => redisStore.get(key) ?? null),
      set: jest.fn(async (key: string, val: string) => {
        redisStore.set(key, val);
      }),
      del: jest.fn(async (key: string) => {
        redisStore.delete(key);
      }),
    };

    const otpService: any = {
      generateOtp: jest.fn().mockResolvedValue('654321'),
      validateOtp: jest.fn().mockResolvedValue(true),
      deleteOtp: jest.fn().mockResolvedValue(undefined),
    };

    const eventEmitter: any = {
      emit: jest.fn(),
    };

    const platformSettings: any = {
      getSettings: jest.fn().mockResolvedValue({ otpExpirySeconds: 900 }),
    };

    const service = new UsersService(
      prisma,
      {} as any,
      redis,
      {} as any,
      {} as any,
      undefined,
      otpService,
      eventEmitter,
      platformSettings,
    );

    return {
      service,
      prisma,
      tx,
      redis,
      redisStore,
      otpService,
      eventEmitter,
    };
  };

  describe('updateUser', () => {
    it('blocks direct unverified email changes with EMAIL_CHANGE_VERIFICATION_REQUIRED', async () => {
      const { service, prisma } = buildService();
      prisma.user.findUnique.mockResolvedValue({
        email: 'old@example.com',
        phone: '+201000000000',
      });

      await expect(
        service.updateUser('u1', {
          name: 'Belal',
          email: 'new@example.com',
        }),
      ).rejects.toThrow(
        new BadRequestException(UserErrors.EMAIL_CHANGE_VERIFICATION_REQUIRED),
      );
      expect(prisma.user.update).not.toHaveBeenCalled();
    });

    it('allows updating name/phone when email is unchanged (case-insensitive)', async () => {
      const { service, prisma } = buildService();
      prisma.user.findUnique.mockResolvedValue({
        email: 'old@example.com',
        phone: '+201000000000',
      });
      prisma.user.update.mockResolvedValue({
        id: 'u1',
        name: 'Belal Updated',
        email: 'old@example.com',
        phone: '+201000000000',
      });

      const res = await service.updateUser('u1', {
        name: 'Belal Updated',
        email: 'OLD@example.com',
      });

      expect(res.name).toBe('Belal Updated');
      expect(prisma.user.update).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.not.objectContaining({
            email: expect.anything(),
            isEmailVerified: false,
          }),
        }),
      );
    });
  });

  describe('requestEmailChange', () => {
    it('rejects when newEmail equals current email', async () => {
      const { service, prisma } = buildService();
      prisma.user.findUnique.mockResolvedValue({
        id: 'u1',
        email: 'same@example.com',
        password: 'hash',
        accounts: [{ provider: 'GOOGLE' }],
      });

      await expect(
        service.requestEmailChange('u1', { newEmail: 'SAME@example.com' }),
      ).rejects.toThrow(new BadRequestException(UserErrors.EMAIL_SAME_AS_OLD));
    });

    it('rejects when currentPassword is missing or wrong for password-bearing accounts', async () => {
      const { service, prisma } = buildService();
      const passwordHash = await bcrypt.hash('Secret123!', 4);
      prisma.user.findUnique.mockResolvedValue({
        id: 'u1',
        email: 'old@example.com',
        password: passwordHash,
        accounts: [],
      });

      await expect(
        service.requestEmailChange('u1', { newEmail: 'next@example.com' }),
      ).rejects.toThrow(
        new BadRequestException(ValidationErrors.PASSWORD_REQUIRED),
      );

      await expect(
        service.requestEmailChange('u1', {
          newEmail: 'next@example.com',
          currentPassword: 'WrongPassword!',
        }),
      ).rejects.toThrow(new UnauthorizedException(UserErrors.INVALID_PASSWORD));
    });

    it('rejects stale sessions for social-only accounts and allows fresh sessions', async () => {
      const { service, prisma } = buildService();
      prisma.user.findUnique.mockResolvedValue({
        id: 'u-social',
        email: 'social@example.com',
        password: null,
        accounts: [{ provider: 'GOOGLE' }],
      });
      prisma.user.findFirst.mockResolvedValue(null);

      const staleIat = Math.floor(Date.now() / 1000) - 3600;
      await expect(
        service.requestEmailChange(
          'u-social',
          { newEmail: 'fresh@example.com' },
          { sub: 'u-social', sid: 's1', role: 'CUSTOMER' as any, verified: true, iat: staleIat },
        ),
      ).rejects.toThrow(new UnauthorizedException(AuthErrors.SESSION_EXPIRED));

      const freshIat = Math.floor(Date.now() / 1000) - 60;
      const ok = await service.requestEmailChange(
        'u-social',
        { newEmail: 'fresh@example.com' },
        { sub: 'u-social', sid: 's1', role: 'CUSTOMER' as any, verified: true, iat: freshIat },
      );
      expect(ok.pendingEmail).toBe('fresh@example.com');
    });

    it('rejects when newEmail is already registered to another user', async () => {
      const { service, prisma } = buildService();
      const passwordHash = await bcrypt.hash('Secret123!', 4);
      prisma.user.findUnique.mockResolvedValue({
        id: 'u1',
        email: 'old@example.com',
        password: passwordHash,
        accounts: [],
      });
      prisma.user.findFirst.mockResolvedValue({ id: 'u2' });

      await expect(
        service.requestEmailChange('u1', {
          newEmail: 'taken@example.com',
          currentPassword: 'Secret123!',
        }),
      ).rejects.toThrow(new ConflictException(UserErrors.EMAIL_ALREADY_EXISTS));
    });

    it('sends OTP via email without mutating user.email yet, flags willUnlinkGoogle, and allows resend to same pending email', async () => {
      const { service, prisma, redisStore, otpService, eventEmitter } =
        buildService();
      const passwordHash = await bcrypt.hash('Secret123!', 4);
      prisma.user.findUnique.mockResolvedValue({
        id: 'u1',
        email: 'old@example.com',
        password: passwordHash,
        accounts: [{ provider: 'GOOGLE' }],
      });
      prisma.user.findFirst.mockResolvedValue(null);

      const res = await service.requestEmailChange('u1', {
        newEmail: '  NewEmail@Example.com ',
        currentPassword: 'Secret123!',
      });

      expect(prisma.user.update).not.toHaveBeenCalled();
      expect(redisStore.get('email_change:pending:u1')).toBe(
        'newemail@example.com',
      );
      expect(otpService.generateOtp).toHaveBeenCalledWith(
        'u1:newemail@example.com',
        'EMAIL_CHANGE',
      );
      expect(eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.AUTH_OTP_REQUESTED,
        new OtpRequestedEvent(
          'newemail@example.com',
          '654321',
          'EMAIL',
          'EMAIL_CHANGE',
        ),
      );
      expect(res.pendingEmail).toBe('newemail@example.com');
      expect(res.willUnlinkGoogle).toBe(true);
      expect(res.hasPassword).toBe(true);

      // Resending OTP to the same already-authorized pending email works without re-entering currentPassword
      const resend = await service.requestEmailChange('u1', {
        newEmail: 'newemail@example.com',
      });
      expect(resend.pendingEmail).toBe('newemail@example.com');
    });
  });

  describe('verifyEmailChange', () => {
    it('rejects if no pending email change matches newEmail', async () => {
      const { service } = buildService();

      await expect(
        service.verifyEmailChange('u1', {
          newEmail: 'new@example.com',
          code: '654321',
        }),
      ).rejects.toThrow(
        new BadRequestException(UserErrors.EMAIL_CHANGE_NOT_PENDING),
      );
    });

    it('rejects invalid OTP without changing email or unlinking Google', async () => {
      const { service, tx, redisStore, otpService } = buildService();
      redisStore.set('email_change:pending:u1', 'new@example.com');
      otpService.validateOtp.mockResolvedValue(false);

      await expect(
        service.verifyEmailChange('u1', {
          newEmail: 'new@example.com',
          code: '000000',
        }),
      ).rejects.toThrow(new BadRequestException(AuthErrors.OTP_INVALID));
      expect(tx.user.update).not.toHaveBeenCalled();
      expect(tx.account.deleteMany).not.toHaveBeenCalled();
    });

    it('updates email, marks verified, and automatically unlinks Google on valid OTP', async () => {
      const { service, tx, redisStore, otpService } = buildService();
      redisStore.set('email_change:pending:u1', 'new@example.com');
      otpService.validateOtp.mockResolvedValue(true);

      tx.user.findUnique.mockResolvedValue({
        id: 'u1',
        email: 'old@example.com',
      });
      tx.user.findFirst.mockResolvedValue(null);
      tx.user.update.mockResolvedValue({ id: 'u1', email: 'new@example.com' });
      tx.account.deleteMany.mockResolvedValue({ count: 1 });
      tx.account.findMany.mockResolvedValue([{ provider: 'APPLE' }]);

      const res = await service.verifyEmailChange('u1', {
        newEmail: 'NEW@example.com',
        code: '654321',
      });

      expect(tx.user.update).toHaveBeenCalledWith({
        where: { id: 'u1' },
        data: {
          email: 'new@example.com',
          isEmailVerified: true,
        },
      });
      expect(tx.account.deleteMany).toHaveBeenCalledWith({
        where: { userId: 'u1', provider: 'GOOGLE' },
      });
      expect(redisStore.has('email_change:pending:u1')).toBe(false);
      expect(res).toEqual(
        expect.objectContaining({
          email: 'new@example.com',
          isEmailVerified: true,
          googleUnlinked: true,
          linkedProviders: ['APPLE'],
        }),
      );
      expect(service['eventEmitter']?.emit).toHaveBeenCalledWith(
        EVENTS.AUTH_EMAIL_CHANGED_ALERT,
        new EmailChangedAlertEvent('old@example.com', 'new@example.com', true),
      );
    });
  });

  describe('MailListener EMAIL_CHANGE template', () => {
    it('sends dedicated email-change verification email mentioning Google unlink', async () => {
      const mailService: any = { sendMail: jest.fn().mockResolvedValue(undefined) };
      const listener = new MailListener(mailService);

      await listener.handleOtpRequested(
        new OtpRequestedEvent(
          'new@example.com',
          '123456',
          'EMAIL',
          'EMAIL_CHANGE',
        ),
      );

      expect(mailService.sendMail).toHaveBeenCalledWith(
        'new@example.com',
        'Verify your new Otlob email',
        expect.stringContaining('123456'),
      );
      expect(mailService.sendMail.mock.calls[0][2]).toContain(
        'automatically unlinked',
      );
    });
  });
});
