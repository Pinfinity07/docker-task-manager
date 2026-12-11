#!/usr/bin/env bash
# Restores the task database from a backup made by backup.sh.
# Usage: restore.sh <file name in the backups volume, or "latest">
set -euo pipefail

: "${DB_HOST:?DB_HOST is required}"
: "${DB_NAME:?DB_NAME is required}"
: "${DB_ROOT_PASSWORD:?DB_ROOT_PASSWORD is required}"

BACKUP_DIR="${BACKUP_DIR:-/backups}"
target="${1:?Usage: restore.sh <backup file name | latest>}"

if [ "$target" = "latest" ]; then
  file="$(find "$BACKUP_DIR" -name "${DB_NAME}-*.sql.gz" -type f | sort | tail -n 1)"
else
  file="$BACKUP_DIR/$(basename "$target")"
fi

if [ -z "$file" ] || [ ! -f "$file" ]; then
  echo "Backup not found: ${file:-no backups in $BACKUP_DIR}" >&2
  exit 1
fi

export MYSQL_PWD="$DB_ROOT_PASSWORD"

echo "Restoring $file into $DB_NAME"
gunzip -c "$file" | mysql --host="$DB_HOST" --user=root
echo "Restore complete"
