-- AlterTable: add showOnHome flag for multi-placement offers (default true for Home-only offers)
ALTER TABLE "product_offers" ADD COLUMN "showOnHome" BOOLEAN NOT NULL DEFAULT true;

-- CreateTable: join table for placing a single offer across multiple business types (VendorVertical)
CREATE TABLE "product_offer_verticals" (
    "offerId" TEXT NOT NULL,
    "verticalId" TEXT NOT NULL,
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "product_offer_verticals_pkey" PRIMARY KEY ("offerId","verticalId")
);

-- CreateIndex
CREATE INDEX "product_offers_showOnHome_isActive_sortOrder_idx" ON "product_offers"("showOnHome", "isActive", "sortOrder");

-- CreateIndex
CREATE INDEX "product_offer_verticals_verticalId_offerId_idx" ON "product_offer_verticals"("verticalId", "offerId");

-- AddForeignKey
ALTER TABLE "product_offer_verticals" ADD CONSTRAINT "product_offer_verticals_offerId_fkey" FOREIGN KEY ("offerId") REFERENCES "product_offers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "product_offer_verticals" ADD CONSTRAINT "product_offer_verticals_verticalId_fkey" FOREIGN KEY ("verticalId") REFERENCES "vendor_verticals"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Backfill existing single-vertical offers losslessly:
-- Offers that previously had a verticalId were shown ONLY in that vertical (not on Home).
INSERT INTO "product_offer_verticals" ("offerId", "verticalId")
SELECT "id", "verticalId"
FROM "product_offers"
WHERE "verticalId" IS NOT NULL
ON CONFLICT DO NOTHING;

UPDATE "product_offers"
SET "showOnHome" = false
WHERE "verticalId" IS NOT NULL;
