-- Add dedicated payment/wallet push preference toggle on notification_settings.
ALTER TABLE "notification_settings" ADD COLUMN IF NOT EXISTS "paymentUpdates" BOOLEAN NOT NULL DEFAULT true;
