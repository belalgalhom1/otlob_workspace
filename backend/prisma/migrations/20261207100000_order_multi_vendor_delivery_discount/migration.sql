-- Snapshot multi-vendor combined delivery discount percentage & EGP amount on orders
-- so Customer and Admin receipts display the exact applied discount accurately.
ALTER TABLE "orders"
  ADD COLUMN IF NOT EXISTS "multiVendorDeliveryDiscountPercent" DOUBLE PRECISION NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS "multiVendorDeliveryDiscountAmount" INTEGER NOT NULL DEFAULT 0;
