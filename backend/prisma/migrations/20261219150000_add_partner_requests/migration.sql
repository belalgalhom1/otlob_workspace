-- CreateEnum
CREATE TYPE "PartnerBusinessRole" AS ENUM ('OWNER', 'MANAGER', 'OPERATIONS', 'MARKETING', 'OTHER');

-- CreateEnum
CREATE TYPE "PartnerRequestStatus" AS ENUM ('PENDING', 'CONTACTED', 'APPROVED', 'REJECTED');

-- CreateTable
CREATE TABLE "partner_requests" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "businessName" TEXT NOT NULL,
    "firstName" TEXT NOT NULL,
    "lastName" TEXT NOT NULL,
    "businessType" TEXT NOT NULL,
    "verticalId" TEXT,
    "branchesCount" INTEGER NOT NULL DEFAULT 1,
    "roleInBusiness" "PartnerBusinessRole" NOT NULL DEFAULT 'OWNER',
    "hasTradeLicense" BOOLEAN NOT NULL DEFAULT false,
    "email" TEXT NOT NULL,
    "mobileNumber" TEXT NOT NULL,
    "storeLandline" TEXT,
    "whatsappUpdates" BOOLEAN NOT NULL DEFAULT false,
    "notes" TEXT,
    "status" "PartnerRequestStatus" NOT NULL DEFAULT 'PENDING',
    "adminNotes" TEXT,
    "reviewedById" TEXT,
    "reviewedAt" TIMESTAMPTZ(3),
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "partner_requests_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "partner_requests_userId_status_idx" ON "partner_requests"("userId", "status");

-- CreateIndex
CREATE INDEX "partner_requests_status_createdAt_idx" ON "partner_requests"("status", "createdAt" DESC);

-- CreateIndex
CREATE INDEX "partner_requests_verticalId_idx" ON "partner_requests"("verticalId");

-- AddForeignKey
ALTER TABLE "partner_requests" ADD CONSTRAINT "partner_requests_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "partner_requests" ADD CONSTRAINT "partner_requests_reviewedById_fkey" FOREIGN KEY ("reviewedById") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "partner_requests" ADD CONSTRAINT "partner_requests_verticalId_fkey" FOREIGN KEY ("verticalId") REFERENCES "vendor_verticals"("id") ON DELETE SET NULL ON UPDATE CASCADE;
