-- Allow half-pound / piaster precision (2-decimal EGP) on internal wallets,
-- wallet transactions, top-up requests, and aggregated financial statistics,
-- while keeping customer-facing Order totals as whole EGP integers (rounded up).

ALTER TABLE "vendors"
  ALTER COLUMN "walletBalance" TYPE DOUBLE PRECISION USING "walletBalance"::DOUBLE PRECISION;

ALTER TABLE "vendor_wallet_transactions"
  ALTER COLUMN "amount" TYPE DOUBLE PRECISION USING "amount"::DOUBLE PRECISION,
  ALTER COLUMN "balanceAfter" TYPE DOUBLE PRECISION USING "balanceAfter"::DOUBLE PRECISION;

ALTER TABLE "vendor_statistics"
  ALTER COLUMN "totalRevenue" TYPE DOUBLE PRECISION USING "totalRevenue"::DOUBLE PRECISION,
  ALTER COLUMN "totalCommission" TYPE DOUBLE PRECISION USING "totalCommission"::DOUBLE PRECISION,
  ALTER COLUMN "totalTax" TYPE DOUBLE PRECISION USING "totalTax"::DOUBLE PRECISION;

ALTER TABLE "app_statistics"
  ALTER COLUMN "totalAdminRevenue" TYPE DOUBLE PRECISION USING "totalAdminRevenue"::DOUBLE PRECISION,
  ALTER COLUMN "totalDeliveryFees" TYPE DOUBLE PRECISION USING "totalDeliveryFees"::DOUBLE PRECISION;

ALTER TABLE "drivers"
  ALTER COLUMN "walletBalance" TYPE DOUBLE PRECISION USING "walletBalance"::DOUBLE PRECISION;

ALTER TABLE "driver_shifts"
  ALTER COLUMN "totalEarnings" TYPE DOUBLE PRECISION USING "totalEarnings"::DOUBLE PRECISION;

ALTER TABLE "driver_wallet_transactions"
  ALTER COLUMN "amount" TYPE DOUBLE PRECISION USING "amount"::DOUBLE PRECISION,
  ALTER COLUMN "balanceAfter" TYPE DOUBLE PRECISION USING "balanceAfter"::DOUBLE PRECISION;

ALTER TABLE "driver_statistics"
  ALTER COLUMN "totalEarnings" TYPE DOUBLE PRECISION USING "totalEarnings"::DOUBLE PRECISION;

ALTER TABLE "driver_managers"
  ALTER COLUMN "walletBalance" TYPE DOUBLE PRECISION USING "walletBalance"::DOUBLE PRECISION;

ALTER TABLE "driver_manager_wallet_transactions"
  ALTER COLUMN "amount" TYPE DOUBLE PRECISION USING "amount"::DOUBLE PRECISION,
  ALTER COLUMN "balanceAfter" TYPE DOUBLE PRECISION USING "balanceAfter"::DOUBLE PRECISION;

ALTER TABLE "wallet_top_up_requests"
  ALTER COLUMN "amount" TYPE DOUBLE PRECISION USING "amount"::DOUBLE PRECISION;
