#!/usr/bin/env bash
# Create a Solace client username/password via SEMP v2 (default VPN).
#
# Usage:
#   ./scripts/solace-create-user.sh [username] [password] [semp_host:port] [admin_user] [admin_pass]
# Examples:
#   ./scripts/solace-create-user.sh
#   ./scripts/solace-create-user.sh demo DemoPass123
#   ./scripts/solace-create-user.sh demo DemoPass123 127.0.0.1:8098 admin admin
set -euo pipefail

USERNAME="${1:-demo}"
PASSWORD="${2:-DemoPass123}"
SEMP="${3:-127.0.0.1:8098}"
ADMIN_USER="${4:-admin}"
ADMIN_PASS="${5:-admin}"
VPN="${VPN:-default}"

echo "Creating Solace clientUsername '$USERNAME' on VPN '$VPN' via http://${SEMP} ..."
code=$(curl -s -o /tmp/solace-create-user.out -w '%{http_code}' -u "${ADMIN_USER}:${ADMIN_PASS}" \
  -X POST "http://${SEMP}/SEMP/v2/config/msgVpns/${VPN}/clientUsernames" \
  -H 'Content-Type: application/json' \
  -d "{\"clientUsername\":\"${USERNAME}\",\"password\":\"${PASSWORD}\",\"enabled\":true}")

echo "HTTP $code"
head -c 500 /tmp/solace-create-user.out; echo

# If already exists, PATCH password/enabled
if [[ "$code" == "400" ]] || [[ "$code" == "409" ]]; then
  echo "Create failed (maybe exists) — updating password/enabled via PATCH ..."
  code=$(curl -s -o /tmp/solace-create-user.out -w '%{http_code}' -u "${ADMIN_USER}:${ADMIN_PASS}" \
    -X PATCH "http://${SEMP}/SEMP/v2/config/msgVpns/${VPN}/clientUsernames/${USERNAME}" \
    -H 'Content-Type: application/json' \
    -d "{\"password\":\"${PASSWORD}\",\"enabled\":true}")
  echo "PATCH HTTP $code"
  head -c 500 /tmp/solace-create-user.out; echo
fi

echo
echo "List users:"
echo "  curl -s -u ${ADMIN_USER}:${ADMIN_PASS} 'http://${SEMP}/SEMP/v2/config/msgVpns/${VPN}/clientUsernames'"
echo "Messaging test (REST):"
echo "  curl -s -u ${USERNAME}:${PASSWORD} -X POST 'http://127.0.0.1:9000/TOPIC/demo/hello' -H 'Content-Type: text/plain' -d 'hello'"
