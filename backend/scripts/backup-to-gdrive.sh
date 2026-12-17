#!/usr/bin/env bash
# ==============================================================================
# Otlob Automated Full Backup Script (Project Folder + PostgreSQL Dump -> ZIP -> Google Drive)
# Designed to run safely from crontab every 30 minutes:
#   */30 * * * * /opt/otlobegy-backend/scripts/backup-to-gdrive.sh >> /var/log/otlob-backup.log 2>&1
# ==============================================================================

set -euo pipefail
umask 077

# ─── Configuration (override via environment variables if needed) ─────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="${APP_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
APP_PARENT="$(dirname "$APP_DIR")"
APP_NAME_DIR="$(basename "$APP_DIR")"
ENV_FILE="${ENV_FILE:-$APP_DIR/.env}"

# rclone remote name (created via `rclone config`) and destination folder on Drive
RCLONE_REMOTE="${RCLONE_REMOTE:-gdrive}"
RCLONE_BASE_PATH="${RCLONE_BASE_PATH:-otlob-backups}"

# Number of latest ZIP backups to keep on Google Drive (1 = keep only the newest
# backup, automatically deleting the previous one AFTER the new upload succeeds)
KEEP_BACKUPS="${KEEP_BACKUPS:-1}"

# Set to "true" to also include heavy/regenerable folders in the ZIP
INCLUDE_NODE_MODULES="${INCLUDE_NODE_MODULES:-false}"
INCLUDE_LOGS="${INCLUDE_LOGS:-false}"

# Lockfile to prevent overlapping runs if a backup takes longer than 2 hours
LOCK_FILE="${LOCK_FILE:-/tmp/otlob-backup.lock}"

# ─── Helpers ──────────────────────────────────────────────────────────────────
log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*"
}

die() {
  log "ERROR: $*"
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command '$1' is not installed."
}

# ─── Preflight checks ─────────────────────────────────────────────────────────
require_cmd pg_dump
require_cmd zip
require_cmd rclone
require_cmd flock

# Acquire non-blocking lock
exec 200>"$LOCK_FILE"
if ! flock -n 200; then
  log "Another backup instance is already running (lock: $LOCK_FILE). Skipping."
  exit 0
fi

[[ -d "$APP_DIR" ]] || die "Project directory not found at $APP_DIR"
[[ -f "$ENV_FILE" ]] || die ".env file not found at $ENV_FILE"

# Staging directory (always cleaned up on exit)
TIMESTAMP="$(date '+%Y-%m-%d_%H-%M-%S')"
TMP_DIR="$(mktemp -d -t otlob-backup-XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# Extract DATABASE_URL safely without executing .env as shell code
RAW_DB_URL="$(grep -E '^[[:space:]]*DATABASE_URL=' "$ENV_FILE" | tail -n 1 | sed -E 's/^[[:space:]]*DATABASE_URL=//')"
RAW_DB_URL="${RAW_DB_URL%\"}"
RAW_DB_URL="${RAW_DB_URL#\"}"
RAW_DB_URL="${RAW_DB_URL%\'}"
RAW_DB_URL="${RAW_DB_URL#\'}"
RAW_DB_URL="${RAW_DB_URL%$'\r'}"

[[ -n "$RAW_DB_URL" ]] || die "DATABASE_URL is empty or missing in $ENV_FILE"

# Strip Prisma-only `?schema=...` and safely parse credentials even if the
# password contains `@`, `#`, `:`, or other special characters.
require_cmd node

DB_PARTS_FILE="${TMP_DIR}/db.env"
node -e '
const fs = require("fs");
const raw = process.argv[1] || "";
const noScheme = raw.replace(/^postgres(?:ql)?:\/\//i, "");
const lastAt = noScheme.lastIndexOf("@");
const auth = lastAt >= 0 ? noScheme.slice(0, lastAt) : "";
const rest = lastAt >= 0 ? noScheme.slice(lastAt + 1) : noScheme;
const colonIdx = auth.indexOf(":");
const rawUser = colonIdx >= 0 ? auth.slice(0, colonIdx) : auth;
const rawPass = colonIdx >= 0 ? auth.slice(colonIdx + 1) : "";
const safeDecode = (v) => { try { return decodeURIComponent(v); } catch { return v; } };
const slashIdx = rest.indexOf("/");
const hostPort = slashIdx >= 0 ? rest.slice(0, slashIdx) : rest;
const dbAndQuery = slashIdx >= 0 ? rest.slice(slashIdx + 1) : "";
const dbName = dbAndQuery.split("?")[0];
const hpColon = hostPort.lastIndexOf(":");
const host = hpColon >= 0 ? hostPort.slice(0, hpColon) : hostPort;
const port = hpColon >= 0 ? hostPort.slice(hpColon + 1) : "5432";
const sq = String.fromCharCode(39);
const shQuote = (v) => sq + String(v).split(sq).join(sq + "\\" + sq + sq) + sq;
const out = [
  "PGHOST=" + shQuote(host || "localhost"),
  "PGPORT=" + shQuote(port || "5432"),
  "PGUSER=" + shQuote(safeDecode(rawUser)),
  "PGPASSWORD=" + shQuote(safeDecode(rawPass)),
  "PGDATABASE=" + shQuote(safeDecode(dbName)),
].join("\n") + "\n";
fs.writeFileSync(process.argv[2], out, { mode: 0o600 });
' "$RAW_DB_URL" "$DB_PARTS_FILE"

# shellcheck disable=SC1090
source "$DB_PARTS_FILE"
export PGHOST PGPORT PGUSER PGPASSWORD PGDATABASE
rm -f "$DB_PARTS_FILE"

[[ -n "${PGDATABASE:-}" ]] || die "Could not parse database name from DATABASE_URL"

DEST_ROOT="${RCLONE_REMOTE}:${RCLONE_BASE_PATH}"
ZIP_FILENAME="otlob_backup_${TIMESTAMP}.zip"
ZIP_LOCAL_PATH="${TMP_DIR}/${ZIP_FILENAME}"

log "=== Starting Otlob full ZIP backup ($TIMESTAMP) ==="
log "Project dir: $APP_DIR | Destination: ${DEST_ROOT}/${ZIP_FILENAME}"

# ─── 1. PostgreSQL Database Dump ──────────────────────────────────────────────
mkdir -p "${TMP_DIR}/database"
DB_DUMP_PATH="${TMP_DIR}/database/otlob_db_${TIMESTAMP}.dump"

log "Dumping PostgreSQL database..."
pg_dump \
  --format=custom \
  --compress=6 \
  --no-owner \
  --no-privileges \
  --file="$DB_DUMP_PATH"

[[ -s "$DB_DUMP_PATH" ]] || die "Database dump file is empty!"
DB_SIZE="$(du -h "$DB_DUMP_PATH" | awk '{print $1}')"
log "Database dump created ($DB_SIZE)."

# ─── 2. Package Project Folder + Database Dump into One ZIP ───────────────────
ZIP_EXCLUDES=(
  "${APP_NAME_DIR}/.git/*"
  "${APP_NAME_DIR}/dist/*"
  "${APP_NAME_DIR}/*.log"
)

if [[ "$INCLUDE_NODE_MODULES" != "true" ]]; then
  ZIP_EXCLUDES+=("${APP_NAME_DIR}/node_modules/*")
fi

if [[ "$INCLUDE_LOGS" != "true" ]]; then
  ZIP_EXCLUDES+=("${APP_NAME_DIR}/storage/logs/*")
fi

log "Zipping project folder (${APP_DIR})..."
(
  cd "$APP_PARENT"
  zip -r -y -q "$ZIP_LOCAL_PATH" "$APP_NAME_DIR" -x "${ZIP_EXCLUDES[@]}"
)

log "Adding database dump into ZIP..."
(
  cd "$TMP_DIR"
  zip -r -q "$ZIP_LOCAL_PATH" database
)

[[ -s "$ZIP_LOCAL_PATH" ]] || die "ZIP archive is empty!"
ZIP_SIZE="$(du -h "$ZIP_LOCAL_PATH" | awk '{print $1}')"
log "Backup ZIP created ($ZIP_SIZE): $ZIP_FILENAME"

# ─── 3. Upload ZIP to Google Drive ────────────────────────────────────────────
log "Uploading ${ZIP_FILENAME} to ${DEST_ROOT}/..."
rclone copyto \
  "$ZIP_LOCAL_PATH" \
  "${DEST_ROOT}/${ZIP_FILENAME}" \
  --retries 3 \
  --low-level-retries 5 \
  --stats-one-line

log "Upload completed successfully."

# ─── 4. Verify New Upload & Delete Previous Backups ───────────────────────────
if [[ "$KEEP_BACKUPS" -gt 0 ]]; then
  log "Verifying uploaded backup before cleaning older backups..."
  if rclone lsf "$DEST_ROOT" --include "$ZIP_FILENAME" | grep -Fxq "$ZIP_FILENAME"; then
    # Filenames contain sortable YYYY-MM-DD_HH-MM-SS timestamps; keep the newest N
    OLD_BACKUPS="$(rclone lsf "$DEST_ROOT" --include "otlob_backup_*.zip" | sort -r | tail -n +"$((KEEP_BACKUPS + 1))")"
    if [[ -n "$OLD_BACKUPS" ]]; then
      while IFS= read -r old_file; do
        [[ -z "$old_file" ]] && continue
        log "Deleting old backup from Google Drive: $old_file"
        rclone deletefile "${DEST_ROOT}/${old_file}" --drive-use-trash=false || true
      done <<< "$OLD_BACKUPS"
    fi
  else
    log "WARN: Could not verify ${ZIP_FILENAME} on Drive — keeping existing backups untouched."
  fi
fi

log "=== Full backup finished successfully (${ZIP_FILENAME}, ${ZIP_SIZE}) ==="
