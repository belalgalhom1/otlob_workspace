import { BadRequestException, ConflictException, ForbiddenException } from '@nestjs/common';
import { Language, Role, VendorMemberRole } from '@prisma/client';
import { VendorMembersService } from './vendor-members.service';
import {
  UserErrors,
  VendorMemberErrors,
} from '../../../common/constants/response.constants';

describe('VendorMembersService (job title, invites & role hierarchy)', () => {
  const makePrisma = () => {
    const tx = {
      $executeRaw: jest.fn(),
      user: {
        create: jest.fn(),
        update: jest.fn(),
      },
      vendorBranch: { findFirst: jest.fn() },
      vendorMember: {
        findFirst: jest.fn(),
        create: jest.fn(),
        update: jest.fn(),
        delete: jest.fn(),
        count: jest.fn(),
      },
    };
    const prisma = {
      vendor: { findFirst: jest.fn().mockResolvedValue({ id: 'vendor-1' }) },
      user: { findFirst: jest.fn() },
      vendorBranch: { findFirst: jest.fn() },
      vendorMember: {
        findMany: jest.fn(),
        findUnique: jest.fn(),
      },
      $transaction: jest.fn((cb: (t: typeof tx) => unknown) => cb(tx)),
      _tx: tx,
    };
    return prisma;
  };

  it('saves trimmed title and titleAr on user when adding a vendor member by userId', async () => {
    const prisma = makePrisma();
    prisma.user.findFirst.mockResolvedValue({
      id: 'user-1',
      phone: '+201012345678',
      role: Role.VENDOR_MEMBER,
    });
    prisma.vendorMember.findUnique.mockResolvedValue(null);
    prisma._tx.vendorMember.create.mockResolvedValue({
      id: 'member-1',
      userId: 'user-1',
      role: VendorMemberRole.MANAGER,
      user: {
        id: 'user-1',
        name: 'Ahmed',
        title: 'Shift Supervisor',
        titleAr: 'مشرف وردية',
      },
    });

    const service = new VendorMembersService(prisma as any);
    const result = await service.addMember('vendor-1', {
      userId: 'user-1',
      role: VendorMemberRole.MANAGER,
      title: '  Shift Supervisor  ',
      titleAr: '  مشرف وردية  ',
    });

    expect(prisma._tx.user.update).toHaveBeenCalledWith({
      where: { id: 'user-1' },
      data: {
        title: 'Shift Supervisor',
        titleAr: 'مشرف وردية',
      },
    });
    expect(result.user.titleAr).toBe('مشرف وردية');
  });

  it('resolves existing CUSTOMER by email, promotes to VENDOR_MEMBER, and backfills missing phone', async () => {
    const prisma = makePrisma();
    prisma.user.findFirst
      .mockResolvedValueOnce({ id: 'user-2', phone: null, role: Role.CUSTOMER }) // byEmail
      .mockResolvedValueOnce(null) // byPhone
      .mockResolvedValueOnce(null); // phoneTaken check
    prisma.vendorMember.findUnique.mockResolvedValue(null);
    prisma._tx.vendorMember.create.mockResolvedValue({
      id: 'member-2',
      userId: 'user-2',
      role: VendorMemberRole.STAFF,
      user: { id: 'user-2', phone: '+201012345678', titleAr: 'كاشير' },
    });

    const service = new VendorMembersService(prisma as any);
    await service.addMember(
      'vendor-1',
      {
        email: 'cashier@alkheir.com',
        phone: '01012345678',
        role: VendorMemberRole.STAFF,
        titleAr: 'كاشير',
      },
      VendorMemberRole.MANAGER,
    );

    expect(prisma._tx.user.update).toHaveBeenCalledWith({
      where: { id: 'user-2' },
      data: {
        titleAr: 'كاشير',
        phone: '+201012345678',
        role: Role.VENDOR_MEMBER,
      },
    });
  });

  it('creates an unverified invited VENDOR_MEMBER account when email and phone do not exist yet', async () => {
    const prisma = makePrisma();
    prisma.user.findFirst
      .mockResolvedValueOnce(null) // byEmail
      .mockResolvedValueOnce(null); // byPhone
    prisma._tx.user.create.mockResolvedValue({ id: 'invited-user-1' });
    prisma._tx.vendorMember.create.mockResolvedValue({
      id: 'member-new',
      userId: 'invited-user-1',
      role: VendorMemberRole.STAFF,
      user: {
        id: 'invited-user-1',
        name: 'new.staff',
        email: 'new.staff@alkheir.com',
        phone: '+201099887766',
        title: 'Cashier',
        titleAr: 'كاشير',
        isEmailVerified: false,
      },
    });

    const service = new VendorMembersService(prisma as any);
    const result = await service.addMember(
      'vendor-1',
      {
        email: 'New.Staff@Alkheir.com',
        phone: '01099887766',
        role: VendorMemberRole.STAFF,
        title: 'Cashier',
        titleAr: 'كاشير',
      },
      VendorMemberRole.OWNER,
    );

    expect(prisma._tx.user.create).toHaveBeenCalledWith({
      data: {
        email: 'new.staff@alkheir.com',
        phone: '+201099887766',
        name: 'new.staff',
        role: Role.VENDOR_MEMBER,
        language: Language.AR,
        password: null,
        isEmailVerified: false,
        isPhoneVerified: false,
        title: 'Cashier',
        titleAr: 'كاشير',
      },
      select: { id: true },
    });
    expect(prisma._tx.vendorMember.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: {
          vendorId: 'vendor-1',
          userId: 'invited-user-1',
          role: VendorMemberRole.STAFF,
          branchId: null,
        },
      }),
    );
    expect(result.user.isEmailVerified).toBe(false);
  });

  it('rejects when email and phone resolve to two different users', async () => {
    const prisma = makePrisma();
    prisma.user.findFirst
      .mockResolvedValueOnce({
        id: 'user-a',
        phone: '+201000000001',
        role: Role.VENDOR_MEMBER,
      })
      .mockResolvedValueOnce({
        id: 'user-b',
        phone: '+201000000002',
        role: Role.CUSTOMER,
      });

    const service = new VendorMembersService(prisma as any);
    await expect(
      service.addMember('vendor-1', {
        email: 'a@alkheir.com',
        phone: '+201000000002',
        role: VendorMemberRole.STAFF,
      }),
    ).rejects.toThrow(new ConflictException(UserErrors.PHONE_ALREADY_EXISTS));
  });

  it('forbids MANAGER from adding, promoting to, editing, or removing an OWNER', async () => {
    const prisma = makePrisma();
    const service = new VendorMembersService(prisma as any);

    await expect(
      service.addMember(
        'vendor-1',
        {
          email: 'owner2@alkheir.com',
          phone: '01012345678',
          role: VendorMemberRole.OWNER,
        },
        VendorMemberRole.MANAGER,
      ),
    ).rejects.toThrow(
      new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS),
    );

    prisma._tx.vendorMember.findFirst.mockResolvedValue({
      id: 'owner-member',
      vendorId: 'vendor-1',
      userId: 'owner-user',
      role: VendorMemberRole.OWNER,
    });

    await expect(
      service.updateRole(
        'vendor-1',
        'owner-member',
        { role: VendorMemberRole.STAFF },
        VendorMemberRole.MANAGER,
      ),
    ).rejects.toThrow(
      new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS),
    );

    await expect(
      service.removeMember(
        'vendor-1',
        'owner-member',
        'manager-user',
        VendorMemberRole.MANAGER,
      ),
    ).rejects.toThrow(
      new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS),
    );
  });

  it('forbids STAFF from adding, updating, or removing any team member', async () => {
    const prisma = makePrisma();
    const service = new VendorMembersService(prisma as any);

    await expect(
      service.addMember(
        'vendor-1',
        {
          email: 'peer@alkheir.com',
          phone: '01012345678',
          role: VendorMemberRole.STAFF,
        },
        VendorMemberRole.STAFF,
      ),
    ).rejects.toThrow(
      new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS),
    );

    await expect(
      service.updateRole(
        'vendor-1',
        'member-1',
        { role: VendorMemberRole.STAFF },
        VendorMemberRole.STAFF,
      ),
    ).rejects.toThrow(
      new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS),
    );

    await expect(
      service.removeMember(
        'vendor-1',
        'member-1',
        'staff-user',
        VendorMemberRole.STAFF,
      ),
    ).rejects.toThrow(
      new ForbiddenException(VendorMemberErrors.INSUFFICIENT_PERMISSIONS),
    );
  });

  it('updates or clears user job title when updating a vendor member role', async () => {
    const prisma = makePrisma();
    prisma._tx.vendorMember.findFirst.mockResolvedValue({
      id: 'member-1',
      vendorId: 'vendor-1',
      userId: 'user-1',
      role: VendorMemberRole.STAFF,
    });
    prisma._tx.vendorMember.update.mockResolvedValue({
      id: 'member-1',
      role: VendorMemberRole.MANAGER,
      user: {
        id: 'user-1',
        name: 'Ahmed',
        title: null,
        titleAr: 'مدير عمليات',
      },
    });

    const service = new VendorMembersService(prisma as any);
    await service.updateRole(
      'vendor-1',
      'member-1',
      {
        role: VendorMemberRole.MANAGER,
        title: '   ',
        titleAr: 'مدير عمليات',
      },
      VendorMemberRole.MANAGER,
    );

    expect(prisma._tx.user.update).toHaveBeenCalledWith({
      where: { id: 'user-1' },
      data: {
        title: null,
        titleAr: 'مدير عمليات',
      },
    });
  });

  it('allows SUPER_ADMIN to remove the sole OWNER of a vendor while still blocking non-SUPER_ADMIN', async () => {
    const prisma = makePrisma();
    prisma._tx.vendorMember.findFirst.mockResolvedValue({
      id: 'owner-member-1',
      vendorId: 'vendor-1',
      userId: 'owner-user-1',
      role: VendorMemberRole.OWNER,
    });
    prisma._tx.vendorMember.delete = jest.fn().mockResolvedValue({});
    prisma._tx.vendorMember.count = jest.fn().mockResolvedValue(0);
    prisma._tx.conversation = { findMany: jest.fn().mockResolvedValue([]) };

    const service = new VendorMembersService(prisma as any);

    // Regular ADMIN still cannot remove the last owner
    await expect(
      service.removeMember(
        'vendor-1',
        'owner-member-1',
        'admin-user-1',
        undefined,
        Role.ADMIN,
      ),
    ).rejects.toThrow(BadRequestException);

    // SUPER_ADMIN can remove the sole owner
    await expect(
      service.removeMember(
        'vendor-1',
        'owner-member-1',
        'super-admin-1',
        undefined,
        Role.SUPER_ADMIN,
      ),
    ).resolves.toEqual({ message: 'common.success.resource_deleted' });
    expect(prisma._tx.vendorMember.delete).toHaveBeenCalledWith({
      where: { id: 'owner-member-1' },
    });
  });

  it('allows SUPER_ADMIN to demote the sole OWNER of a vendor while still blocking non-SUPER_ADMIN', async () => {
    const prisma = makePrisma();
    prisma._tx.vendorMember.findFirst.mockResolvedValue({
      id: 'owner-member-1',
      vendorId: 'vendor-1',
      userId: 'owner-user-1',
      role: VendorMemberRole.OWNER,
    });
    prisma._tx.vendorMember.update.mockResolvedValue({
      id: 'owner-member-1',
      role: VendorMemberRole.MANAGER,
      user: { id: 'owner-user-1', name: 'Owner' },
    });
    prisma._tx.vendorMember.count = jest.fn().mockResolvedValue(0);

    const service = new VendorMembersService(prisma as any);

    await expect(
      service.updateRole(
        'vendor-1',
        'owner-member-1',
        { role: VendorMemberRole.MANAGER },
        undefined,
        Role.ADMIN,
      ),
    ).rejects.toThrow(BadRequestException);

    const updated = await service.updateRole(
      'vendor-1',
      'owner-member-1',
      { role: VendorMemberRole.MANAGER },
      undefined,
      Role.SUPER_ADMIN,
    );
    expect(updated.role).toBe(VendorMemberRole.MANAGER);
  });
});
