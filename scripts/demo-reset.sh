#!/usr/bin/env bash
# Tear down the messaging demo stack so you can start clean from docker pull.
#
# Removes:
#   - containers: messaging-lab, ibmmq, solace
#   - Compose volumes for IBM MQ / Solace data (queues, VPN users, etc.)
#   - local images: rcarioto/messaging-lab:latest and messaging-lab:latest
#
# Does NOT remove IBM/Solace base images (icr.io/.../mq, solace/...) unless you pass --all-images.
#
# Usage:
#   ./scripts/demo-reset.sh
#   ./scripts/demo-reset.sh --all-images
#   ./scripts/demo-reset.sh --yes          # skip confirmation
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

ALL_IMAGES=0
ASSUME_YES=0
for arg in "$@"; do
  case "$arg" in
    --all-images) ALL_IMAGES=1 ;;
    --yes|-y) ASSUME_YES=1 ;;
    -h|--help)
      sed -n '2,20p' "$0"
      exit 0
      ;;
  esac
done

echo "This will remove demo containers, IBM MQ/Solace data volumes, and the messaging-lab image(s)."
echo "Next demo start will need: docker pull + docker run (and compose up for ibmmq/solace)."
if [[ "$ASSUME_YES" -ne 1 ]]; then
  read -r -p "Continue? [y/N] " ans
  case "$ans" in
    y|Y|yes|YES) ;;
    *) echo "Aborted."; exit 1 ;;
  esac
fi

echo
echo "==> Stopping / removing containers"
docker stop messaging-lab ibmmq solace 2>/dev/null || true
docker rm -f messaging-lab ibmmq solace 2>/dev/null || true

echo
echo "==> Removing Compose IBM MQ / Solace services (if defined in this project)"
docker compose stop ibmmq solace 2>/dev/null || true
docker compose rm -f ibmmq solace 2>/dev/null || true

echo
echo "==> Removing IBM MQ / Solace data volumes"
# Compose prefixes volume names with the project directory name
mapfile -t vols < <(docker volume ls -q | grep -E '(^|_)ibmmq-data$|(^|_)solace-data$' || true)
if ((${#vols[@]})); then
  docker volume rm "${vols[@]}" || true
  printf '  removed: %s\n' "${vols[@]}"
else
  echo "  (no ibmmq-data / solace-data volumes found)"
fi

echo
echo "==> Removing messaging-lab images (forces a fresh pull/build next time)"
docker rmi rcarioto/messaging-lab:latest 2>/dev/null || true
docker rmi messaging-lab:latest 2>/dev/null || true

if [[ "$ALL_IMAGES" -eq 1 ]]; then
  echo
  echo "==> --all-images: also removing IBM MQ / Solace base images"
  docker images --format '{{.Repository}}:{{.Tag}}' | grep -E 'ibm-messaging/mq|solace/solace-pubsub' | while read -r img; do
    docker rmi "$img" 2>/dev/null || true
  done
fi

echo
echo "Reset complete. Start again with:"
echo "  docker compose up -d ibmmq solace"
echo "  docker pull rcarioto/messaging-lab:latest"
echo "  docker run -d --name messaging-lab --shm-size=1g \\"
echo "    -p 6379:6379 -p 61616:61616 -p 61613:61613 -p 1883:1883 -p 5672:5672 -p 8161:8161 \\"
echo "    -p 5675:5675 -p 15672:15672 -p 9092:9092 -p 9094:9094 -p 4222:4222 -p 8222:8222 \\"
echo "    -p 5001:5000 -p 8086:8086 \\"
echo "    rcarioto/messaging-lab:latest"
echo
echo "See docs/DEMO_GUIDE.md (Before you start)."
