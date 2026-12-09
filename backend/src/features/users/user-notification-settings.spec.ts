import { UsersService } from './users.service';

describe('UsersService notification settings', () => {
  it('includes paymentUpdates=true in default notification settings', async () => {
    const prisma: any = {
      notificationSetting: {
        findUnique: jest.fn().mockResolvedValue(null),
      },
    };
    const service = new UsersService(
      prisma,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
    );

    const result = await service.getNotificationSettings('user-1');

    expect(result).toEqual({
      pushEnabled: true,
      orderUpdates: true,
      chatMessages: true,
      promotions: true,
      system: true,
      ticketUpdates: true,
      paymentUpdates: true,
    });
  });

  it('upserts paymentUpdates via updateNotificationSettings', async () => {
    const updatedRow = {
      id: 'ns-1',
      userId: 'user-1',
      pushEnabled: true,
      orderUpdates: true,
      chatMessages: true,
      promotions: true,
      system: true,
      ticketUpdates: true,
      paymentUpdates: false,
      updatedAt: new Date(),
    };
    const prisma: any = {
      notificationSetting: {
        upsert: jest.fn().mockResolvedValue(updatedRow),
      },
    };
    const service = new UsersService(
      prisma,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
    );

    const result = await service.updateNotificationSettings('user-1', {
      paymentUpdates: false,
    });

    expect(prisma.notificationSetting.upsert).toHaveBeenCalledWith({
      where: { userId: 'user-1' },
      create: { userId: 'user-1', paymentUpdates: false },
      update: { paymentUpdates: false },
    });
    expect(result.paymentUpdates).toBe(false);
  });
});
