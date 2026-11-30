-- AlterTable
ALTER TABLE "product_offers" ADD COLUMN "verticalId" TEXT;

-- CreateIndex
CREATE INDEX "product_offers_verticalId_isActive_sortOrder_idx" ON "product_offers"("verticalId", "isActive", "sortOrder");

-- AddForeignKey
ALTER TABLE "product_offers" ADD CONSTRAINT "product_offers_verticalId_fkey" FOREIGN KEY ("verticalId") REFERENCES "vendor_verticals"("id") ON DELETE SET NULL ON UPDATE CASCADE;
