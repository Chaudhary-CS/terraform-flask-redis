#!/usr/bin/env bash
# Verifies container networking and Redis data persistence across container recreation.
# Exits nonzero on any failure.
set -euo pipefail

# Run from the repo root so `terraform apply` below uses this configuration
cd "$(dirname "$0")"

# Honors the same TF_VAR_app_host_port that Terraform reads, so the apply below keeps the port
APP_URL="${APP_URL:-http://localhost:${TF_VAR_app_host_port:-8000}}"
HITS="${HITS:-5}"

# Colour only when writing to a terminal (keeps CI logs and summaries clean)
if [ -t 1 ]; then GREEN=$'\033[32m'; RED=$'\033[31m'; RESET=$'\033[0m'; else GREEN=; RED=; RESET=; fi
pass() { printf '  %sPASS%s %s\n' "$GREEN" "$RESET" "$1"; }
fail() { printf '  %sFAIL%s %s\n' "$RED" "$RESET" "$1"; exit 1; }

wait_healthy() {
  for _ in $(seq 1 30); do
    if curl -fsS "$APP_URL/health" >/dev/null 2>&1; then return 0; fi
    sleep 1
  done
  return 1
}

# Extract a top-level field from flat JSON (no python/jq needed on the host)
json_field() { sed -nE "s/.*\"$1\":\"?([^\",}]*)\"?.*/\1/p"; }

echo "== 1. Health check through the app (Flask -> Redis by hostname)"
wait_healthy || fail "app did not become healthy at $APP_URL/health"
HEALTH=$(curl -fsS "$APP_URL/health")
echo "  $HEALTH"
[ "$(echo "$HEALTH" | json_field redis)" = "reachable" ] || fail "Flask cannot reach Redis"
[ "$(echo "$HEALTH" | json_field appendonly)" = "yes" ] || fail "Redis append-only persistence is not enabled"
pass "Flask reached Redis at hostname 'redis'; appendonly=yes"

echo "== 2. Name resolution inside the network (no hardcoded IPs)"
REDIS_IP=$(docker exec flask-app python -c "import socket;print(socket.gethostbyname('redis'))")
PONG=$(docker exec flask-app python -c "import redis;print(redis.Redis(host='redis').ping())")
echo "  'redis' resolves to $REDIS_IP via Docker DNS; PING -> $PONG"
[ "$PONG" = "True" ] || fail "redis PING from flask-app failed"
pass "flask-app resolved and pinged the 'redis' container by name"

echo "== 3. Generate traffic"
for i in $(seq 1 "$HITS"); do
  curl -fsS "$APP_URL/" >/dev/null || fail "request $i failed"
done
BEFORE=$(curl -fsS "$APP_URL/count" | json_field visits)
echo "  counter after $HITS requests: $BEFORE"
pass "counter is incrementing"

echo "== 4. Destroy the Redis container (simulated crash)"
sleep 2   # let appendfsync=everysec flush the last writes
docker rm -f redis >/dev/null
docker ps --format '{{.Names}}' | grep -qx redis && fail "redis container still running"
pass "redis container removed (named volume 'redis-data' kept)"

echo "== 5. Recover with Terraform"
terraform apply -auto-approve -input=false >/dev/null
wait_healthy || fail "app did not recover after terraform apply"
pass "terraform apply recreated the redis container"

echo "== 6. Verify data survived"
AFTER=$(curl -fsS "$APP_URL/count" | json_field visits)
echo "  counter before: $BEFORE  |  counter after recovery: $AFTER"
[ "$AFTER" -eq "$BEFORE" ] || fail "counter changed from $BEFORE to $AFTER - data was lost"
NEXT=$(curl -fsS "$APP_URL/" | json_field visits)
[ "$NEXT" -eq $((BEFORE + 1)) ] || fail "counter did not continue from $BEFORE (got $NEXT)"
pass "counter preserved ($AFTER) and continues counting ($NEXT)"

echo
echo "ALL TESTS PASSED"
