#!/usr/bin/env bash
# End-to-end check of the production stack on one machine: builds the images,
# starts compose.production.yml with DOMAIN=localhost (Caddy then uses its own
# local certificate authority), and checks HTTPS, the API, the HTTP redirect,
# and a backup + restore round trip. Used by CI; needs ports 80 and 443 free.
set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT=task-manager-smoke
TAG=smoke
ENV_FILE="$(mktemp)"

cat > "$ENV_FILE" <<ENV
DOMAIN=localhost
ACME_EMAIL=smoke-test@example.com
DB_NAME=task_manager
DB_USER=task_manager
DB_PASSWORD=smoke-app-password
DB_ROOT_PASSWORD=smoke-root-password
IMAGE_TAG=$TAG
ENV

compose() {
  docker compose -p "$PROJECT" -f compose.production.yml --env-file "$ENV_FILE" "$@"
}

cleanup() {
  status=$?
  if [ "$status" -ne 0 ]; then
    compose logs --tail=50 || true
  fi
  compose down -v --remove-orphans >/dev/null 2>&1 || true
  rm -f "$ENV_FILE"
  exit "$status"
}
trap cleanup EXIT

step() { echo; echo "==> $*"; }

fail() { echo "FAIL: $*" >&2; exit 1; }

api() { curl -sSk --fail-with-body "$@"; }

# grep on a captured string, not a pipe: with pipefail, `cmd | grep -q`
# can fail when grep exits before cmd finishes writing.
contains() { grep -qi -- "$2" <<<"$1"; }

# SKIP_BUILD=1 reuses images already tagged :smoke.
if [ "${SKIP_BUILD:-0}" != "1" ]; then
  step "Building images"
  docker build -q -t "ghcr.io/pinfinity07/docker-task-manager-server:$TAG" server
  docker build -q -t "ghcr.io/pinfinity07/docker-task-manager-client:$TAG" client
fi

step "Starting the production stack"
compose up -d --wait --wait-timeout 180

step "Checking HTTPS and the API"
for _ in $(seq 1 30); do
  api https://localhost/api/health >/dev/null 2>&1 && break
  sleep 2
done
[ "$(api https://localhost/api/health)" = '{"status":"ok"}' ] || fail "health check"
contains "$(api https://localhost/)" '<div id="root">' || fail "React app not served"
contains "$(api -D - -o /dev/null https://localhost/)" '^strict-transport-security' \
  || fail "HSTS header missing"

redirect="$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' http://localhost/)"
case "$redirect" in
  30[18]" https://localhost/") ;;
  *) fail "HTTP should redirect to HTTPS, got: $redirect" ;;
esac

step "Checking the app uses the non-root database account"
created="$(api -X POST -H 'Content-Type: application/json' \
  -d '{"title":"Smoke test task"}' https://localhost/api/tasks)"
contains "$created" '"title":"Smoke test task"' || fail "create task: $created"
id="$(echo "$created" | sed -E 's/.*"id":([0-9]+).*/\1/')"
[ "$(compose exec -T server printenv DB_USER)" = task_manager ] || fail "DB_USER"

step "Backing up, deleting the task, and restoring"
compose exec -T -e BACKUP_RUN_ONCE=1 backup /scripts/backup.sh
api -X DELETE "https://localhost/api/tasks/$id" >/dev/null
contains "$(api https://localhost/api/tasks)" 'Smoke test task' && fail "task not deleted"
compose exec -T backup /scripts/restore.sh latest
contains "$(api https://localhost/api/tasks)" 'Smoke test task' || fail "task not restored"

step "Checking the API refuses to start without its settings"
if output="$(docker run --rm -e DB_HOST=x \
  "ghcr.io/pinfinity07/docker-task-manager-server:$TAG" node index.js 2>&1)"; then
  fail "server started without DB settings"
fi
contains "$output" 'DB_PASSWORD is required' || fail "config error: $output"

echo
echo "Smoke test passed"
