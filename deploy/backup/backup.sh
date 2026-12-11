#!/usr/bin/env bash
# Dumps the task database to a gzipped SQL file, then deletes dumps older than
# the retention period. Runs in a loop inside the `backup` Compose service;
# set BACKUP_RUN_ONCE=1 to take a single backup and exit.
set -euo pipefail

: "${DB_HOST:?DB_HOST is required}"
: "${DB_NAME:?DB_NAME is required}"
: "${DB_ROOT_PASSWORD:?DB_ROOT_PASSWORD is required}"

BACKUP_DIR="${BACKUP_DIR:-/backups}"
BACKUP_INTERVAL_SECONDS="${BACKUP_INTERVAL_SECONDS:-86400}"
BACKUP_RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-7}"

# Read by mysqldump, so the password never appears in the process list.
export MYSQL_PWD="$DB_ROOT_PASSWORD"

backup() {
  local stamp file
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  file="$BACKUP_DIR/${DB_NAME}-${stamp}.sql.gz"

  # Write to a temporary name first, so a failed dump never looks like a
  # finished backup.
  # Checked explicitly: `set -e` is ignored inside a function called with ||.
  if ! mysqldump \
    --host="$DB_HOST" \
    --user=root \
    --single-transaction \
    --routines \
    --triggers \
    --no-tablespaces \
    --databases "$DB_NAME" \
    | gzip > "$file.partial"; then
    rm -f "$file.partial"
    return 1
  fi

  mv "$file.partial" "$file"
  echo "Backup written: $file"

  find "$BACKUP_DIR" -name "${DB_NAME}-*.sql.gz" -type f \
    -mtime +"$BACKUP_RETENTION_DAYS" -print -delete
}

mkdir -p "$BACKUP_DIR"

if [ "${BACKUP_RUN_ONCE:-0}" = "1" ]; then
  backup
  exit 0
fi

while true; do
  # One failed run (say, MySQL restarting) shouldn't stop future backups.
  backup || echo "Backup failed; retrying in ${BACKUP_INTERVAL_SECONDS}s" >&2
  sleep "$BACKUP_INTERVAL_SECONDS"
done
