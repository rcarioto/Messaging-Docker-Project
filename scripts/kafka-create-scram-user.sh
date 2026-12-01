#!/usr/bin/env bash
# Create or update a Kafka SCRAM-SHA-256 user inside the messaging-lab container.
# Works over the open PLAINTEXT port (9092). Authenticated clients then use port 9094.
#
# Usage:
#   ./scripts/kafka-create-scram-user.sh [username] [password] [container]
# Examples:
#   ./scripts/kafka-create-scram-user.sh
#   ./scripts/kafka-create-scram-user.sh demo DemoPass123
#   ./scripts/kafka-create-scram-user.sh alice 's3cret' messaging-lab
set -euo pipefail

USERNAME="${1:-demo}"
PASSWORD="${2:-DemoPass123}"
CONTAINER="${3:-messaging-lab}"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Container '$CONTAINER' is not running."
  echo "Start it first (see docs/DEMO_GUIDE.md or docs/USAGE_GUIDE.md)."
  exit 1
fi

echo "Creating/updating SCRAM-SHA-256 user '$USERNAME' on $CONTAINER ..."
docker exec "$CONTAINER" /opt/kafka/bin/kafka-configs.sh \
  --bootstrap-server localhost:9092 \
  --alter \
  --entity-type users \
  --entity-name "$USERNAME" \
  --add-config "SCRAM-SHA-256=[password=${PASSWORD}]"

echo
echo "Current credential metadata:"
docker exec "$CONTAINER" /opt/kafka/bin/kafka-configs.sh \
  --bootstrap-server localhost:9092 \
  --describe \
  --entity-type users \
  --entity-name "$USERNAME"

echo
echo "Use this user on the SASL port (host 9094):"
echo "  security.protocol=SASL_PLAINTEXT"
echo "  sasl.mechanism=SCRAM-SHA-256"
echo "  username=$USERNAME  password=<the password you set>"
