-- Add per-app versioning & store URL columns for Driver App and Vendor Admin App
-- (existing android*/ios* columns remain the Customer App settings & fallback).
ALTER TABLE "platform_settings"
  ADD COLUMN IF NOT EXISTS "driverAndroidMinVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "driverAndroidLatestVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "driverAndroidForceUpdate" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "driverAndroidStoreUrl" TEXT,
  ADD COLUMN IF NOT EXISTS "driverIosMinVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "driverIosLatestVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "driverIosForceUpdate" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "driverIosStoreUrl" TEXT,
  ADD COLUMN IF NOT EXISTS "vendorAndroidMinVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "vendorAndroidLatestVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "vendorAndroidForceUpdate" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "vendorAndroidStoreUrl" TEXT,
  ADD COLUMN IF NOT EXISTS "vendorIosMinVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "vendorIosLatestVersion" TEXT NOT NULL DEFAULT '1.0.0',
  ADD COLUMN IF NOT EXISTS "vendorIosForceUpdate" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "vendorIosStoreUrl" TEXT;
