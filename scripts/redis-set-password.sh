#!/usr/bin/env bash
# Set (or clear) Redis requirepass on the messaging-lab container.
# In-memory on this image — a container restart clears it unless redis.conf is persisted.
#
# Usage:
#   ./scripts/redis-set-password.sh [password] [container]
#   ./scripts/redis-set-password.sh --clear [container]
# Examples:
#   ./scripts/redis-set-password.sh
#   ./scripts/redis-set-password.sh DemoPass123
#   ./scripts/redis-set-password.sh --clear
set -euo pipefail

CLEAR=0
PASSWORD="DemoPass123"
CONTAINER="messaging-lab"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,12p' "$0"
  exit 0
fi

if [[ "${1:-}" == "--clear" ]]; then
  CLEAR=1
  CONTAINER="${2:-messaging-lab}"
else
  PASSWORD="${1:-DemoPass123}"
  CONTAINER="${2:-messaging-lab}"
fi

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Container '$CONTAINER' is not running."
  echo "Start it first (see docs/DEMO_GUIDE.md or docs/USAGE_GUIDE.md)."
  exit 1
fi

redis_cli() {
  # Try anonymous first, then common demo password.
  if docker exec "$CONTAINER" redis-cli "$@" >/tmp/redis-helper.out 2>/tmp/redis-helper.err; then
    cat /tmp/redis-helper.out
    return 0
  fi
  if docker exec "$CONTAINER" redis-cli -a DemoPass123 --no-auth-warning "$@" >/tmp/redis-helper.out 2>/tmp/redis-helper.err; then
    cat /tmp/redis-helper.out
    return 0
  fi
  if [[ -n "${PASSWORD}" && "$PASSWORD" != "DemoPass123" ]]; then
    if docker exec "$CONTAINER" redis-cli -a "$PASSWORD" --no-auth-warning "$@" >/tmp/redis-helper.out 2>/tmp/redis-helper.err; then
      cat /tmp/redis-helper.out
      return 0
    fi
  fi
  cat /tmp/redis-helper.err >&2 || true
  return 1
}

if [[ "$CLEAR" -eq 1 ]]; then
  echo "Clearing Redis requirepass on $CONTAINER ..."
  # Empty argv is easy to lose through wrappers — clear via bash inside the container.
  if ! docker exec "$CONTAINER" bash -c 'redis-cli CONFIG SET requirepass ""' >/dev/null 2>&1; then
    docker exec "$CONTAINER" bash -c 'redis-cli -a DemoPass123 --no-auth-warning CONFIG SET requirepass ""' >/dev/null
  fi
  echo "Anonymous PING:"
  docker exec "$CONTAINER" redis-cli PING
else
  echo "Setting Redis requirepass on $CONTAINER ..."
  redis_cli CONFIG SET requirepass "$PASSWORD"
  echo "Anonymous (expect NOAUTH):"
  docker exec "$CONTAINER" redis-cli PING || true
  echo "Authenticated:"
  docker exec "$CONTAINER" redis-cli -a "$PASSWORD" --no-auth-warning PING
  echo
  echo "Clients must use password: $PASSWORD"
fi
