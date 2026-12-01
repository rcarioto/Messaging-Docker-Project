#!/usr/bin/env bash
# Create DEMO.QUEUE on IBM MQ (ibmmq container) and grant the app user access.
#
# Usage:
#   ./scripts/ibmmq-create-demo-queue.sh [queue] [principal] [container] [qmgr]
# Examples:
#   ./scripts/ibmmq-create-demo-queue.sh
#   ./scripts/ibmmq-create-demo-queue.sh DEMO.QUEUE app ibmmq QM1
set -euo pipefail

QUEUE="${1:-DEMO.QUEUE}"
PRINCIPAL="${2:-app}"
CONTAINER="${3:-ibmmq}"
QMGR="${4:-QM1}"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Container '$CONTAINER' is not running."
  echo "Start it with: docker compose up -d ibmmq"
  exit 1
fi

echo "Defining queue '$QUEUE' on $CONTAINER /$QMGR for principal '$PRINCIPAL' ..."
docker exec -i "$CONTAINER" bash -c "cat <<EOF | runmqsc $QMGR
DEFINE QLOCAL($QUEUE) REPLACE
ALTER QLOCAL($QUEUE) DEFPSIST(YES)
SET AUTHREC PROFILE($QUEUE) OBJTYPE(QUEUE) PRINCIPAL($PRINCIPAL) AUTHADD(PUT,GET,BROWSE,INQ)
DISPLAY QLOCAL($QUEUE)
EOF"

echo
echo "Verify with runmqsc:"
docker exec -i "$CONTAINER" bash -c "echo \"DISPLAY QLOCAL($QUEUE) CURDEPTH\" | runmqsc $QMGR" | tail -20

echo
echo "App credentials for messaging/REST demos default to: app / passw0rd"
echo "Note: rotating the app password requires recreating the container with a new MQ_APP_PASSWORD."
echo "  See docker-compose.yml (MQ_APP_PASSWORD) and docs/DEMO_GUIDE.md Phase 3."
