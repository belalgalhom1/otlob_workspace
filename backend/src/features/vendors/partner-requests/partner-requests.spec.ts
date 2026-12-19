import { BadRequestException } from '@nestjs/common';
import {
  NotificationType,
  PartnerBusinessRole,
  PartnerRequestStatus,
  Role,
} from '@prisma/client';
import { PartnerRequestErrors } from '../../../common/constants/response.constants';
import { PartnerRequestsService } from './partner-requests.service';

describe('PartnerRequestsService', () => {
  const customerActor = {
    sub: 'cust-user-1',
    role: Role.CUSTOMER,
    email: 'ahmed@otlob.test',
  } as any;

  const superAdminActor = {
    sub: 'super-admin-1',
    role: Role.SUPER_ADMIN,
    email: 'admin@otlob.test',
  } as any;

  const baseRow = {
    id: 'pr-1',
    userId: 'cust-user-1',
    businessName: 'Nile Grill',
    firstName: 'Ahmed',
    lastName: 'El-Alfy',
    businessType: 'Restaurants',
    verticalId: 'vert-1',
    branchesCount: 2,
    roleInBusiness: PartnerBusinessRole.OWNER,
    hasTradeLicense: true,
    email: 'ahmed@store.com',
    mobileNumber: '+201097345351',
    storeLandline: '+20502345678',
    whatsappUpdates: true,
    notes: 'Mansoura main branch',
    status: PartnerRequestStatus.PENDING,
    adminNotes: null,
    reviewedById: null,
    reviewedAt: null,
    createdAt: new Date(),
    updatedAt: new Date(),
    applicant: {
      id: 'cust-user-1',
      name: 'Ahmed El-Alfy',
      avatar: null,
      phone: '+201097345351',
      email: 'ahmed@otlob.test',
    },
    reviewedBy: null,
  };

  it('creates a partner registration request and immediately notifies all active SUPER_ADMIN users', async () => {
    const notifications = {
      create: jest.fn().mockResolvedValue({ id: 'notif-1' }),
    };

    const prisma: any = {
      partnerRequest: {
        findFirst: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue(baseRow),
      },
      vendorVertical: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'vert-1',
          name: 'Restaurants',
          nameAr: 'مطاعم',
        }),
      },
      user: {
        findMany: jest
          .fn()
          .mockResolvedValue([{ id: 'super-admin-1' }, { id: 'super-admin-2' }]),
      },
    };

    const service = new PartnerRequestsService(prisma, notifications as any);
    const result = await service.create(customerActor, {
      businessName: 'Nile Grill',
      firstName: 'Ahmed',
      lastName: 'El-Alfy',
      businessType: 'Restaurants',
      verticalId: 'vert-1',
      branchesCount: 2,
      roleInBusiness: PartnerBusinessRole.OWNER,
      hasTradeLicense: true,
      email: 'ahmed@store.com',
      mobileNumber: '+201097345351',
      storeLandline: '+20502345678',
      whatsappUpdates: true,
      notes: 'Mansoura main branch',
    });

    expect(result.businessName).toBe('Nile Grill');
    expect(result.status).toBe(PartnerRequestStatus.PENDING);
    expect(prisma.partnerRequest.create).toHaveBeenCalledTimes(1);
    expect(notifications.create).toHaveBeenCalledTimes(2);
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'super-admin-1',
        type: NotificationType.SYSTEM,
        titleAr: 'طلب انضمام شريك جديد',
        data: expect.objectContaining({
          kind: 'partner_request',
          route: 'partner_requests',
          requestId: 'pr-1',
          applicantUserId: 'cust-user-1',
          mobileNumber: '+201097345351',
          businessName: 'Nile Grill',
        }),
      }),
    );
  });

  it('rejects duplicate submission when customer already has a PENDING partner request', async () => {
    const prisma: any = {
      partnerRequest: {
        findFirst: jest.fn().mockResolvedValue({ id: 'existing-pr' }),
      },
    };

    const service = new PartnerRequestsService(prisma);
    await expect(
      service.create(customerActor, {
        businessName: 'Duplicate Store',
        firstName: 'Ahmed',
        lastName: 'Ali',
        businessType: 'Pharmacy',
        branchesCount: 1,
        roleInBusiness: PartnerBusinessRole.OWNER,
        hasTradeLicense: false,
        email: 'a@b.com',
        mobileNumber: '+201000000000',
      }),
    ).rejects.toThrow(
      new BadRequestException(PartnerRequestErrors.ALREADY_PENDING),
    );
  });

  it('updates request status and notifies the applicant customer', async () => {
    const notifications = {
      create: jest.fn().mockResolvedValue({ id: 'notif-2' }),
    };

    const prisma: any = {
      partnerRequest: {
        findUnique: jest.fn().mockResolvedValue(baseRow),
        update: jest.fn().mockResolvedValue({
          ...baseRow,
          status: PartnerRequestStatus.APPROVED,
          adminNotes: 'Verified and onboarded',
          reviewedById: 'super-admin-1',
          reviewedBy: { id: 'super-admin-1', name: 'Super Admin' },
        }),
      },
    };

    const service = new PartnerRequestsService(prisma, notifications as any);
    const updated = await service.updateStatus(superAdminActor, 'pr-1', {
      status: PartnerRequestStatus.APPROVED,
      adminNotes: 'Verified and onboarded',
    });

    expect(updated.status).toBe(PartnerRequestStatus.APPROVED);
    expect(prisma.partnerRequest.update).toHaveBeenCalledTimes(1);
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'cust-user-1',
        titleAr: 'تمت الموافقة على طلب الشراكة!',
      }),
    );
  });
});
