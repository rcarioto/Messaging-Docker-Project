#!/usr/bin/env bash
# Add an ActiveMQ user for console + broker (JAAS) auth in messaging-lab.
# Updates users.properties, groups.properties, jetty-realm.properties, enables
# jaasAuthenticationPlugin if missing, then restarts ActiveMQ.
#
# Usage:
#   ./scripts/activemq-create-user.sh [username] [password] [container]
# Examples:
#   ./scripts/activemq-create-user.sh
#   ./scripts/activemq-create-user.sh demo DemoPass123
set -euo pipefail

USERNAME="${1:-demo}"
PASSWORD="${2:-DemoPass123}"
CONTAINER="${3:-messaging-lab}"
CONF=/opt/activemq/conf

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Container '$CONTAINER' is not running."
  echo "Start it first (see docs/DEMO_GUIDE.md or docs/USAGE_GUIDE.md)."
  exit 1
fi

echo "Adding ActiveMQ user '$USERNAME' on $CONTAINER ..."

docker exec -u root -i "$CONTAINER" env \
  AMQ_USER="$USERNAME" AMQ_PASS="$PASSWORD" AMQ_CONF="$CONF" \
  bash -s <<'EOS'
set -euo pipefail
CONF="${AMQ_CONF}"
USER="${AMQ_USER}"
PASS="${AMQ_PASS}"

ensure_trailing_newline() {
  local f="$1"
  [[ -f "$f" ]] || touch "$f"
  if [[ -s "$f" ]] && [[ -n "$(tail -c 1 "$f" || true)" ]]; then
    printf '\n' >> "$f"
  fi
}

ensure_trailing_newline "$CONF/users.properties"
ensure_trailing_newline "$CONF/groups.properties"
ensure_trailing_newline "$CONF/jetty-realm.properties"

# Repair common corruption if a previous run appended without a newline
sed -i "s/admin=admin${USER}=/admin=admin\\n${USER}=/" "$CONF/users.properties" || true
sed -i "s/admins=adminusers=/admins=admin\\nusers=/" "$CONF/groups.properties" || true
sed -i "s/user: user, user${USER}:/user: user, user\\n${USER}:/" "$CONF/jetty-realm.properties" || true

if grep -qE "^${USER}=" "$CONF/users.properties" 2>/dev/null; then
  sed -i "s|^${USER}=.*|${USER}=${PASS}|" "$CONF/users.properties"
else
  echo "${USER}=${PASS}" >> "$CONF/users.properties"
fi

if grep -qE '^users=' "$CONF/groups.properties"; then
  if ! grep -qE "^users=.*\b${USER}\b" "$CONF/groups.properties"; then
    sed -i "s|^users=\(.*\)|users=\1,${USER}|" "$CONF/groups.properties"
  fi
else
  echo "users=${USER}" >> "$CONF/groups.properties"
fi

if ! grep -qE '^admins=' "$CONF/groups.properties"; then
  echo 'admins=admin' >> "$CONF/groups.properties"
fi

# Console /admin requires the "admin" role in this image's jetty.xml
if grep -qE "^${USER}:" "$CONF/jetty-realm.properties"; then
  sed -i "s|^${USER}:.*|${USER}: ${PASS}, admin|" "$CONF/jetty-realm.properties"
else
  echo "${USER}: ${PASS}, admin" >> "$CONF/jetty-realm.properties"
fi

if ! grep -q 'jaasAuthenticationPlugin' "$CONF/activemq.xml"; then
  python3 - <<PY
from pathlib import Path
path = Path("${CONF}/activemq.xml")
text = path.read_text()
plugin = '''
        <plugins>
            <jaasAuthenticationPlugin configuration="activemq" />
        </plugins>
'''
needle = '        <transportConnectors>'
if needle not in text:
    raise SystemExit('Could not find <transportConnectors> in activemq.xml')
path.write_text(text.replace(needle, plugin + '\n' + needle, 1))
print('Inserted jaasAuthenticationPlugin into activemq.xml')
PY
else
  echo 'jaasAuthenticationPlugin already present'
fi
EOS

echo "Restarting ActiveMQ (clearing any stale broker JVMs) ..."
# NOTE: do not pkill -f a pattern that also appears in this shell command line (self-kill).
docker exec -u root -i "$CONTAINER" bash <<'EOS'
set -e
supervisorctl stop activemq || true
sleep 1
# Prior restarts can leave extra broker JVMs holding :8161
for pid in $(pgrep -f 'activemq.jar start' || true); do
  kill -9 "$pid" 2>/dev/null || true
done
sleep 2
supervisorctl start activemq
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  if supervisorctl status activemq 2>/dev/null | grep -q RUNNING; then
    # Jetty console comes up after the process is RUNNING
    if (echo >/dev/tcp/127.0.0.1/8161) >/dev/null 2>&1; then
      supervisorctl status activemq
      exit 0
    fi
  fi
  sleep 2
done
supervisorctl status activemq || true
exit 1
EOS

echo
echo "Console login: http://localhost:8161/admin  user=$USERNAME password=$PASSWORD"
echo "OpenWire/STOMP should now require credentials from users.properties."
echo "Keep admin/admin for the built-in admin account."
