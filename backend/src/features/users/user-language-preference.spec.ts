import { Language, Role } from '@prisma/client';
import { AuthService } from '../auth/auth.service';
import { UsersService } from './users.service';

describe('Account language preference persistence', () => {
  it('defaults newly registered users to Arabic (Language.AR)', async () => {
    const tx = {
      user: {
        findFirst: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue({
          id: 'new-user-1',
          email: 'newuser@otlob.test',
          phone: null,
          password: 'hash',
          name: 'New Customer',
          role: Role.CUSTOMER,
          language: Language.AR,
          isEmailVerified: false,
          isPhoneVerified: false,
        }),
      },
    };
    const prisma: any = {
      $transaction: jest.fn((fn: (t: any) => Promise<any>) => fn(tx)),
      user: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      session: {
        create: jest.fn().mockResolvedValue({ id: 'sess-1' }),
        update: jest.fn().mockResolvedValue({ id: 'sess-1' }),
      },
    };
    const auth = new AuthService(
      prisma,
      { signAsync: jest.fn().mockResolvedValue('access-token') } as any,
      { signAsync: jest.fn().mockResolvedValue('refresh-token') } as any,
      {
        deleteOtp: jest.fn().mockResolvedValue(undefined),
        generateOtp: jest.fn().mockResolvedValue('123456'),
      } as any,
      { emit: jest.fn() } as any,
      {
        get: jest.fn().mockReturnValue('15m'),
        getOrThrow: jest.fn().mockReturnValue('7d'),
      } as any,
      { disconnectUser: jest.fn() } as any,
      {
        set: jest.fn().mockResolvedValue(undefined),
        get: jest.fn().mockResolvedValue(null),
      } as any,
      {} as any,
    );

    const result = await auth.register({
      email: 'newuser@otlob.test',
      password: 'Password123!',
      name: 'New Customer',
    });

    expect(tx.user.create).toHaveBeenCalledWith({
      data: expect.objectContaining({
        email: 'newuser@otlob.test',
        language: Language.AR,
      }),
    });
    expect(result.user.language).toBe(Language.AR);
  });

  it('persists and returns an existing user language switch via UsersService', async () => {
    const prisma: any = {
      user: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'user-1',
          name: 'Existing User',
          email: 'existing@otlob.test',
          phone: null,
          role: Role.CUSTOMER,
          language: Language.EN,
          avatar: null,
          password: 'hash',
          accounts: [],
          driver: null,
        }),
        update: jest.fn().mockResolvedValue({
          id: 'user-1',
          name: 'Existing User',
          language: Language.EN,
          avatar: null,
          email: 'existing@otlob.test',
          phone: null,
          title: null,
          titleAr: null,
          autoReplyMessage: null,
        }),
      },
    };

    const users = new UsersService(
      prisma,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
    );

    const updated = await users.updateUser('user-1', { language: Language.EN });
    expect(prisma.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'user-1' },
        data: expect.objectContaining({ language: Language.EN }),
      }),
    );
    expect(updated.language).toBe(Language.EN);

    const fetched = await users.getUser('user-1');
    expect(fetched.language).toBe(Language.EN);
  });
});
