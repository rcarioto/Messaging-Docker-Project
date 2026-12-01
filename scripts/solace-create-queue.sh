#!/usr/bin/env bash
# Create a Solace queue via SEMP v2 (default VPN).
#
# Usage:
#   ./scripts/solace-create-queue.sh [queueName] [semp_host:port] [admin_user] [admin_pass]
# Examples:
#   ./scripts/solace-create-queue.sh
#   ./scripts/solace-create-queue.sh demo/queue 127.0.0.1:8098 admin admin
set -euo pipefail

QUEUE="${1:-demo/queue}"
SEMP="${2:-127.0.0.1:8098}"
ADMIN_USER="${3:-admin}"
ADMIN_PASS="${4:-admin}"
VPN="${VPN:-default}"

if ! curl -sf -o /dev/null --connect-timeout 2 "http://${SEMP}/" 2>/dev/null; then
  # still try SEMP; connection errors will show below
  :
fi

echo "Creating Solace queue '$QUEUE' on VPN '$VPN' via http://${SEMP} ..."
code=$(curl -s -o /tmp/solace-create-queue.out -w '%{http_code}' -u "${ADMIN_USER}:${ADMIN_PASS}" \
  -X POST "http://${SEMP}/SEMP/v2/config/msgVpns/${VPN}/queues" \
  -H 'Content-Type: application/json' \
  -d "{\"queueName\":\"${QUEUE}\",\"accessType\":\"exclusive\",\"egressEnabled\":true,\"ingressEnabled\":true,\"permission\":\"consume\"}")

echo "HTTP $code"
head -c 500 /tmp/solace-create-queue.out; echo
if [[ "$code" != "200" && "$code" != "201" ]]; then
  # 400 often means already exists — show list tip
  echo
  echo "If the queue already exists, that is OK. List with:"
  echo "  curl -s -u ${ADMIN_USER}:${ADMIN_PASS} 'http://${SEMP}/SEMP/v2/config/msgVpns/${VPN}/queues'"
fi
