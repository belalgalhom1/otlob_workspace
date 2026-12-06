-- Default new users' preferred language to Arabic without altering existing users' saved preferences.
ALTER TABLE "users" ALTER COLUMN "language" SET DEFAULT 'AR';
