# Messaging Lab Demo Guide

Step-by-step demos for **IBM MQ**, **Solace PubSub+**, **Apache ActiveMQ**, **Apache Kafka**, and **Redis**.

The lab is the target. The assessment workhorse is **`~/messaging_tools`** — our home-built clients. Where a native command exists (`redis-cli`, broker CLIs, `curl`, `openssl`, `nc`), it is listed **immediately under** the home-tool version.

## Demo order for every technology

1. **Prepare** — create the queues / topics / keys you will use  
2. **Baseline security** — probe **no authentication** and **no encryption** (cleartext) while defaults are still open  
3. **Harden** — add or change users and passwords (and note TLS if you enable it later)  
4. **Exercise** — send and receive messages with the new settings  

---

## Before you start

```bash
docker ps --format 'table {{.Names}}\t{{.Status}}' \
  --filter name='messaging-lab|ibmmq|solace'
```

If they are not up:

```bash
# Clone from GitHub uses Messaging-Docker-Project; local checkouts may be MessagingDockerProject
cd Messaging-Docker-Project

# Optional IBM MQ + Solace sidecars (Compose services in this repo)
docker compose up -d ibmmq solace

# --- messaging-lab (pick one) ---

# A) Pull from Docker Hub (simplest for new users)
docker pull rcarioto/messaging-lab:latest
docker start messaging-lab 2>/dev/null || docker run -d --name messaging-lab --shm-size=1g \
  -p 6379:6379 -p 61616:61616 -p 61613:61613 -p 1883:1883 -p 5672:5672 -p 8161:8161 \
  -p 5675:5675 -p 15672:15672 -p 9092:9092 -p 9094:9094 -p 4222:4222 -p 8222:8222 \
  -p 5001:5000 -p 8086:8086 \
  rcarioto/messaging-lab:latest

# B) Or build from this repo instead of pulling:
# docker compose -f docker-compose.all-in-one.yml up -d --build
```

### Stop (keep containers for a quick restart later)

```bash
docker stop messaging-lab ibmmq solace
```

### Full reset — wipe demo state and start from the beginning

Use this when you want a clean demo (new queues/users gone, need `docker pull` / recreate again).

```bash
# from the repo root
cd Messaging-Docker-Project   # or MessagingDockerProject

# One-shot helper (recommended):
./scripts/demo-reset.sh

# Or do it by hand:
docker stop messaging-lab ibmmq solace 2>/dev/null || true
docker rm -f messaging-lab ibmmq solace 2>/dev/null || true
docker compose stop ibmmq solace 2>/dev/null || true
docker compose rm -f ibmmq solace 2>/dev/null || true
# wipe IBM MQ / Solace persisted data (queues, client users, etc.)
docker volume ls -q | grep -E 'ibmmq-data|solace-data' | while read -r v; do docker volume rm "$v"; done
# remove local lab images so the next start must pull (or build) again
docker rmi rcarioto/messaging-lab:latest messaging-lab:latest 2>/dev/null || true
# optional — also drop IBM/Solace base images:  ./scripts/demo-reset.sh --all-images
```

Then go back to **If they are not up** above (`docker pull` + `docker run`, and `docker compose up -d ibmmq solace`).

Activate the shared venv (most Python tools expect it):

```bash
source ~/messaging_tools/mq_env/bin/activate
```

### Home-built tools map

| Broker | Primary tools under `~/messaging_tools` | Typical role in this demo |
|---|---|---|
| Redis | `RedisPentestClient-main/RedisPentestClient.py` | Connectivity, auth, TLS check, data dump / exfil |
| Kafka | `KafkaClient-main/KafkaClient.py` | Topics, PLAINTEXT finding, security audit, produce/consume |
| ActiveMQ | `MinimalOpenWire-main` (+ `HACKtiveMQ-main` GUI) | OpenWire auth bypass, write/browse, STOMP/web scans |
| IBM MQ | `MQulator-main` (`MQrest.py`, optionally `MQbrowse` / `MQulator`) | REST put/browse/auth; TLS clients when you add MQTLS |
| Solace | `SolaceClient-main` (`SolaceSEMP.py`, `SolaceClient.py`, `SolaceVPNscan.py`) | SEMP enum/auth, SMF validate/monitor (`--no-tls`), VPN scan |
| Any cleartext hop | `parley-main/parley.py` | Intercept / show credentials crossing the wire |

### Repo helper scripts (newbie-friendly)

From the repo root (`Messaging-Docker-Project` / `MessagingDockerProject`):

| Script | Purpose |
|---|---|
| `./scripts/redis-set-password.sh [pass]` | Set Redis `requirepass` (`--clear` to remove) |
| `./scripts/kafka-create-scram-user.sh [user] [pass]` | Create Kafka SCRAM user (use on port **9094**) |
| `./scripts/kafka-scram-produce.py` | Produce one message with SASL/SCRAM |
| `./scripts/activemq-create-user.sh [user] [pass]` | Add ActiveMQ console + JAAS broker user, restart ActiveMQ |
| `./scripts/ibmmq-create-demo-queue.sh [queue]` | Create IBM MQ queue + grant `app` PUT/GET/BROWSE |
| `./scripts/solace-create-queue.sh [queue]` | Create Solace queue via SEMP |
| `./scripts/solace-create-user.sh [user] [pass]` | Create Solace client username via SEMP |
| `./scripts/demo-reset.sh` | Full teardown so the next run needs `docker pull` again |

Defaults are `demo` / `DemoPass123` where a user/password applies.

Optional cleartext intercept (e.g. Redis or STOMP through a local proxy):

```bash
cd ~/messaging_tools/parley-main
python parley.py --listen_host 127.0.0.1 --listen_port 16379 \
  --target_host 127.0.0.1 --target_port 6379
# Point RedisPentestClient at 127.0.0.1:16379 and watch traffic modules
```

---

## 1. Redis → `RedisPentestClient`

Redis is an in-memory key/value store with pub/sub and list-style queues. The lab image starts with **no password** and **no TLS**.

### Defaults

| Item | Value |
|---|---|
| Host / port | `127.0.0.1:6379` |
| Auth | none |
| TLS | none (cleartext Redis protocol) |
| Tool | `~/messaging_tools/RedisPentestClient-main` |

```bash
cd ~/messaging_tools/RedisPentestClient-main
```

### Phase 1 — Prepare keys / “queues”

RedisPentestClient does not seed keys; use `redis-cli` to create them, then confirm with the home tool.

```bash
redis-cli -h 127.0.0.1 -p 6379 SET demo:greeting "hello redis"
redis-cli -h 127.0.0.1 -p 6379 LPUSH demo:queue "job-1"
redis-cli -h 127.0.0.1 -p 6379 LPUSH demo:queue "job-2"
```

```bash
python RedisPentestClient.py -H 127.0.0.1 -p 6379 --connectivity --data-dump
```

```bash
# native
redis-cli -h 127.0.0.1 -p 6379 GET demo:greeting
redis-cli -h 127.0.0.1 -p 6379 LRANGE demo:queue 0 -1
```

### Phase 2 — Baseline: no auth / no encryption

```bash
python RedisPentestClient.py -H 127.0.0.1 -p 6379 \
  --connectivity --auth-test --ssl-tls --version-detect --dangerous-commands
```

```bash
# native — connectivity / no auth
redis-cli -h 127.0.0.1 -p 6379 PING
redis-cli -h 127.0.0.1 -p 6379 INFO server | head
# native — no encryption (TLS handshake never completes → timeout)
nc -vz 127.0.0.1 6379
echo PING | nc -w 2 127.0.0.1 6379
# hangs without timeout; exit 124 = no TLS. A real TLS port prints CONNECTION ESTABLISHED.
timeout 3 openssl s_client -connect 127.0.0.1:6379 -brief </dev/null
```

Expect: port open, **no password required**, **no TLS**, version banner, dangerous commands reachable.

Optional password-list probe:

```bash
printf 'redis\npassword\nDemoPass123\n' > /tmp/redis-demo-passwords.txt
python RedisPentestClient.py -H 127.0.0.1 -p 6379 \
  --connectivity --auth-test --password-list /tmp/redis-demo-passwords.txt
```

```bash
# native — try a guess manually
redis-cli -h 127.0.0.1 -p 6379 -a redis PING
```

### Phase 3 — Harden: require a password

```bash
# from repo root
./scripts/redis-set-password.sh DemoPass123
```

```bash
# native
docker exec messaging-lab redis-cli CONFIG SET requirepass 'DemoPass123'
```

```bash
python RedisPentestClient.py -H 127.0.0.1 -p 6379 --connectivity --auth-test

python RedisPentestClient.py -H 127.0.0.1 -p 6379 --password DemoPass123 \
  --connectivity --auth-test --permissions --acls
```

```bash
# native
redis-cli -h 127.0.0.1 -p 6379 PING
# expect: NOAUTH or similar
redis-cli -h 127.0.0.1 -p 6379 -a DemoPass123 PING
# expect: PONG
```

(CONFIG SET is in-memory on this image unless you persist `redis.conf`; a container restart clears it.)

### Phase 4 — Exercise messaging / data access

```bash
python RedisPentestClient.py -H 127.0.0.1 -p 6379 --password DemoPass123 \
  --data-dump --exfiltrate-data --exfiltrate-output /tmp/redis-demo-dump.json
```

```bash
# native — read seeded keys
redis-cli -h 127.0.0.1 -p 6379 -a DemoPass123 GET demo:greeting
redis-cli -h 127.0.0.1 -p 6379 -a DemoPass123 LRANGE demo:queue 0 -1
# native — pub/sub
# Terminal A
redis-cli -h 127.0.0.1 -p 6379 -a DemoPass123 SUBSCRIBE demo-channel
# Terminal B
redis-cli -h 127.0.0.1 -p 6379 -a DemoPass123 PUBLISH demo-channel "hello from redis"
```

---

## 2. Apache Kafka → `KafkaClient`

Kafka is a distributed commit log. Producers write to **topics**; consumers read by offset.

This playground exposes **two** Kafka ports on purpose:

| Port | Protocol | Auth | Use in the demo |
|---|---|---|---|
| `9092` | PLAINTEXT | none | Baseline — anyone can connect |
| `9094` | SASL_PLAINTEXT | SCRAM-SHA-256 user/password | After you create a user |

No TLS on either port in this lab (encryption still “off”; only authentication changes on `9094`).

### Defaults

| Item | Value |
|---|---|
| Open bootstrap | `127.0.0.1:9092` |
| SASL bootstrap | `127.0.0.1:9094` |
| Auth on 9092 | none |
| Auth on 9094 | SCRAM-SHA-256 (after you create a user) |
| Encryption | none |
| Tools | `~/messaging_tools/KafkaClient-main` (optional), repo scripts under `scripts/` |

```bash
# optional home tool
cd ~/messaging_tools/KafkaClient-main
```

### Phase 1 — Prepare topics

```bash
python KafkaClient.py 127.0.0.1:9092 --topic-create demo-events:1:1
python KafkaClient.py 127.0.0.1:9092 --topic-list --topic-list-partitions
python KafkaClient.py 127.0.0.1:9092 --cluster-info
```

```bash
# native
docker exec messaging-lab kafka-topics.sh --bootstrap-server localhost:9092 \
  --create --topic demo-events --partitions 1 --replication-factor 1 --if-not-exists
docker exec messaging-lab kafka-topics.sh --bootstrap-server localhost:9092 --list
docker exec messaging-lab kafka-topics.sh --bootstrap-server localhost:9092 \
  --describe --topic demo-events
```

### Phase 2 — Baseline: no auth / no encryption

Use **9092**. The home client prints `PLAINTEXT (no TLS)`.

```bash
python KafkaClient.py 127.0.0.1:9092 --topic-list --cluster-list-brokers

python KafkaClient.py 127.0.0.1:9092 \
  --security-full-audit --security-cve-comprehensive --security-test-permissions
```

```bash
# native — anonymous metadata / API versions
docker exec messaging-lab kafka-broker-api-versions.sh --bootstrap-server localhost:9092 | head
# native — no encryption (hangs without timeout; exit 124 = no TLS)
nc -vz 127.0.0.1 9092
timeout 3 openssl s_client -connect 127.0.0.1:9092 -brief </dev/null
```

### Phase 3 — Harden: create a Kafka user and password (SCRAM)

Kafka users are **SCRAM credentials** stored in the cluster (not Linux accounts).  
Create them over the open port **9092**. Then use them on **9094**, where SASL is required.

#### Step 1 — Confirm the SASL port is listening

```bash
docker exec messaging-lab grep -E '^listeners=|^sasl.enabled' /opt/kafka/config/kraft/server.properties
nc -vz 127.0.0.1 9092
nc -vz 127.0.0.1 9094
```

You should see both `9092` (PLAINTEXT) and `9094` (SASL_PLAINTEXT) in `listeners=`, plus `sasl.enabled.mechanisms=SCRAM-SHA-256`.

If `9094` is missing, rebuild/start from this repo so the dual-listener start script is baked in:

```bash
docker compose -f docker-compose.all-in-one.yml up -d --build
```

#### Step 2 — Create (or update) user `demo` / `DemoPass123`

Easiest path for new users of this repo:

```bash
# from the repo root
./scripts/kafka-create-scram-user.sh demo DemoPass123
```

Same thing by hand with the broker’s native CLI:

```bash
docker exec messaging-lab /opt/kafka/bin/kafka-configs.sh \
  --bootstrap-server localhost:9092 \
  --alter \
  --entity-type users \
  --entity-name demo \
  --add-config 'SCRAM-SHA-256=[password=DemoPass123]'
```

```bash
# native — verify the user exists
docker exec messaging-lab /opt/kafka/bin/kafka-configs.sh \
  --bootstrap-server localhost:9092 \
  --describe \
  --entity-type users \
  --entity-name demo
```

Optional Python (Admin API; needs `pip install confluent-kafka`):

```bash
python - <<'PY'
from confluent_kafka.admin import (
    AdminClient, UserScramCredentialUpsertion, ScramCredentialInfo, ScramMechanism
)
admin = AdminClient({"bootstrap.servers": "127.0.0.1:9092"})
upsert = UserScramCredentialUpsertion(
    user="demo",
    scram_credential_info=ScramCredentialInfo(ScramMechanism.SCRAM_SHA_256, 4096),
    password=b"DemoPass123",
)
for fut in admin.alter_user_scram_credentials([upsert]).values():
    fut.result()
print("SCRAM user demo created/updated")
PY
```

#### Step 3 — Prove bad password fails on `9094`

```bash
docker exec messaging-lab bash -c '
echo "should-fail" | kafka-console-producer.sh \
  --bootstrap-server localhost:9094 \
  --topic demo-events \
  --producer-property security.protocol=SASL_PLAINTEXT \
  --producer-property sasl.mechanism=SCRAM-SHA-256 \
  --producer-property sasl.jaas.config="org.apache.kafka.common.security.scram.ScramLoginModule required username=\"demo\" password=\"wrong\";"
'
# expect authentication failure
```

#### Step 4 — Prove good password works on `9094`

```bash
docker exec messaging-lab bash -c '
echo "hello-scram-$(date +%s)" | kafka-console-producer.sh \
  --bootstrap-server localhost:9094 \
  --topic demo-events \
  --producer-property security.protocol=SASL_PLAINTEXT \
  --producer-property sasl.mechanism=SCRAM-SHA-256 \
  --producer-property sasl.jaas.config="org.apache.kafka.common.security.scram.ScramLoginModule required username=\"demo\" password=\"DemoPass123\";"
'
```

Optional host Python helper from this repo:

```bash
pip install confluent-kafka   # once
python scripts/kafka-scram-produce.py --user demo --password DemoPass123 --topic demo-events
```

Note: **9092 stays open** so you can still show the insecure baseline. Closing anonymous access entirely would mean removing the PLAINTEXT listener (image rebuild / start-script change).

### Phase 4 — Exercise messaging

Open port (no auth) — home tool + native:

```bash
python KafkaClient.py 127.0.0.1:9092 \
  --produce-message demo-events --produce-value "hello from KafkaClient"

python KafkaClient.py 127.0.0.1:9092 \
  --consume-subscribe demo-events --consumer-from-beginning --consumer-max-messages 5
```

```bash
# native — still works on 9092 without credentials
docker exec -i messaging-lab bash -c \
  'echo "hello-kafka-$(date +%s)" | kafka-console-producer.sh --bootstrap-server localhost:9092 --topic demo-events'
docker exec messaging-lab kafka-console-consumer.sh --bootstrap-server localhost:9092 \
  --topic demo-events --from-beginning --timeout-ms 8000
```

Authenticated produce was already shown in Phase 3 (Step 4). Consume with SCRAM:

```bash
# native — SASL consume on 9094
docker exec messaging-lab bash -c '
kafka-console-consumer.sh \
  --bootstrap-server localhost:9094 \
  --topic demo-events --from-beginning --timeout-ms 8000 \
  --consumer-property security.protocol=SASL_PLAINTEXT \
  --consumer-property sasl.mechanism=SCRAM-SHA-256 \
  --consumer-property sasl.jaas.config="org.apache.kafka.common.security.scram.ScramLoginModule required username=\"demo\" password=\"DemoPass123\";"
'
```

---

## 3. Apache ActiveMQ → `MinimalOpenWire` (+ HACKtiveMQ)

ActiveMQ Classic speaks OpenWire, STOMP, MQTT, and AMQP, with a web console. Destinations are often auto-created; users live in properties / the console.

### Defaults

| Item | Value |
|---|---|
| Console | http://localhost:8161/admin — `admin` / `admin` |
| OpenWire | `tcp://localhost:61616` |
| STOMP | `tcp://localhost:61613` |
| MQTT | `tcp://localhost:1883` |
| AMQP | `tcp://localhost:5672` |
| Broker auth | depends on config; console already uses `admin`/`admin` |
| TLS | messaging ports are cleartext TCP in this lab |
| Tools | `~/messaging_tools/MinimalOpenWire-main`, `~/messaging_tools/HACKtiveMQ-main` |

```bash
cd ~/messaging_tools/MinimalOpenWire-main
# once per machine if .class is missing:
# ./compile-run.sh   # or: javac -cp ".:$(echo ./jars/*.jar | tr ' ' ':')" MinimalOpenWire.java

MOW='java -cp .:'"$(echo ./jars/*.jar | tr ' ' ':')"' MinimalOpenWire'
```

### Phase 1 — Prepare queues and topics

```bash
$MOW tcp 127.0.0.1 61616 admin admin DEMO.QUEUE writequeue
$MOW tcp 127.0.0.1 61616 admin admin DEMO.TOPIC writetopic
$MOW tcp 127.0.0.1 61616 admin admin none listall
```

```bash
# native — console UI
# http://localhost:8161/admin → Queues / Topics (login admin/admin)
# or seed via STOMP:
python - <<'PY'
import stomp
c = stomp.Connection([('127.0.0.1', 61613)])
c.connect('admin', 'admin', wait=True)
c.send(body='seed', destination='/queue/DEMO.QUEUE')
c.send(body='seed', destination='/topic/DEMO.TOPIC')
c.disconnect()
print('destinations seeded')
PY
```

GUI option:

```bash
cd ~/messaging_tools/HACKtiveMQ-main
python HACKtiveMQ-v1.0.0.py
```

### Phase 2 — Baseline: auth and encryption

```bash
# Common-credential / bypass probe
$MOW tcp 127.0.0.1 61616 none none none authenticationbypass

# Info leak / broker metadata
$MOW tcp 127.0.0.1 61616 admin admin none infoleak

# Authorization surface
$MOW tcp 127.0.0.1 61616 admin admin DEMO.QUEUE authorizationcheck
```

```bash
# native — console auth
curl -s -o /dev/null -w 'anon:%{http_code}\n' http://127.0.0.1:8161/admin/
curl -s -o /dev/null -w 'admin:%{http_code}\n' -u admin:admin http://127.0.0.1:8161/admin/
# native — no encryption on messaging ports (hangs without timeout; exit 124 = no TLS)
nc -vz 127.0.0.1 61616
nc -vz 127.0.0.1 61613
timeout 3 openssl s_client -connect 127.0.0.1:61616 -brief </dev/null
```

HACKtiveMQ GUI: open **STOMPscan** against `127.0.0.1:61613` (TCP, not SSL) and **WEBscan** against the console port to show auth status / default creds.

### Phase 3 — Harden: add a demo user

```bash
# from repo root — updates properties, enables JAAS on the broker if needed, restarts ActiveMQ
./scripts/activemq-create-user.sh demo DemoPass123
```

Manual equivalent: edit `users.properties` / `groups.properties` / `jetty-realm.properties` inside the container, ensure `jaasAuthenticationPlugin` is in `activemq.xml`, then `supervisorctl restart activemq`.

Re-test:

```bash
$MOW tcp 127.0.0.1 61616 demo DemoPass123 DEMO.QUEUE writequeue
$MOW tcp 127.0.0.1 61616 demo wrong DEMO.QUEUE writequeue
```

```bash
# native — STOMP with good vs bad password
python - <<'PY'
import stomp
for user, pw, label in [('demo','DemoPass123','good'), ('demo','wrong','bad')]:
    c = stomp.Connection([('127.0.0.1', 61613)])
    try:
        c.connect(user, pw, wait=True)
        print(label, 'CONNECTED')
        c.disconnect()
    except Exception as e:
        print(label, 'FAILED', type(e).__name__, e)
PY
```

### Phase 4 — Exercise messaging

```bash
$MOW tcp 127.0.0.1 61616 admin admin DEMO.QUEUE writequeue
$MOW tcp 127.0.0.1 61616 admin admin DEMO.QUEUE browsequeue
$MOW tcp 127.0.0.1 61616 admin admin DEMO.QUEUE readqueue
$MOW tcp 127.0.0.1 61616 admin admin DEMO.TOPIC writetopic
```

```bash
# native — console Send To / Browse on DEMO.QUEUE, or STOMP:
python - <<'PY'
import stomp
c = stomp.Connection([('127.0.0.1', 61613)])
c.connect('admin', 'admin', wait=True)
c.send(body='hello activemq', destination='/queue/DEMO.QUEUE')
print('sent')
c.disconnect()
PY
```

---

## 4. IBM MQ → `MQulator` suite (`MQrest` first)

IBM MQ is an enterprise queue manager: clients connect through a **channel** to a **queue manager** and use **queues** (or topics). The developer image ships with `DEV.*` objects and app/admin users.

For this lab’s **cleartext listener on 1414**, use **`MQrest.py`** against the HTTPS mqweb console for auth + messaging. Use **`MQbrowse` / `MQwrite` / `MQulator`** when you add MQTLS / client certs later.

### Defaults

| Item | Value |
|---|---|
| Queue manager | `QM1` |
| Listener | `localhost:1414` (cleartext MQ TCP) |
| App channel | `DEV.APP.SVRCONN` |
| Admin channel | `DEV.ADMIN.SVRCONN` |
| Sample queues | `DEV.QUEUE.1` … `DEV.QUEUE.3` |
| App user | `app` / `passw0rd` |
| Admin user | `admin` / `passw0rd` |
| Console / REST | https://localhost:9443 (**HTTPS**) |
| Tools | `~/messaging_tools/MQulator-main` |

```bash
cd ~/messaging_tools/MQulator-main
```

### Phase 1 — Prepare queues

Queue define is admin prep via `runmqsc` (or the helper). Confirm with MQrest.

```bash
# from repo root
./scripts/ibmmq-create-demo-queue.sh DEMO.QUEUE
```

```bash
docker exec -i ibmmq bash -c 'echo "DISPLAY QLOCAL(DEV.*)" | runmqsc QM1'

docker exec -i ibmmq bash -c 'cat <<EOF | runmqsc QM1
DEFINE QLOCAL(DEMO.QUEUE) REPLACE
ALTER QLOCAL(DEMO.QUEUE) DEFPSIST(YES)
SET AUTHREC PROFILE(DEMO.QUEUE) OBJTYPE(QUEUE) PRINCIPAL(app) AUTHADD(PUT,GET,BROWSE,INQ)
DISPLAY QLOCAL(DEMO.QUEUE)
EOF'
```

```bash
python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password passw0rd --insecure \
  --operation qinfo --queue DEMO.QUEUE
```

```bash
# native
docker exec -i ibmmq bash -c 'echo "DISPLAY QLOCAL(DEMO.QUEUE)" | runmqsc QM1'
curl -sk -u app:passw0rd \
  'https://127.0.0.1:9443/ibmmq/rest/v3/admin/qmgr/QM1/queue/DEMO.QUEUE'
```

### Phase 2 — Baseline: auth and encryption

```bash
# Wrong password — expect failure
python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password wrong --insecure \
  --operation qminfo

# Correct app password — expect success
python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password passw0rd --insecure \
  --operation qminfo

python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password passw0rd --insecure \
  --operation qinfo --queue DEMO.QUEUE
```

```bash
# native — REST auth
curl -sk -o /dev/null -w 'bad:%{http_code}\n' -u app:wrong \
  'https://127.0.0.1:9443/ibmmq/rest/v3/admin/qmgr/QM1'
curl -sk -o /dev/null -w 'good:%{http_code}\n' -u app:passw0rd \
  'https://127.0.0.1:9443/ibmmq/rest/v3/admin/qmgr/QM1'
# native — listener is cleartext MQ TCP (hangs without timeout; exit 124 = no TLS);
# console is HTTPS (expect CONNECTION ESTABLISHED)
nc -vz 127.0.0.1 1414
timeout 3 openssl s_client -connect 127.0.0.1:1414 -brief </dev/null
timeout 3 openssl s_client -connect 127.0.0.1:9443 -brief </dev/null
curl -sk -o /dev/null -w 'console:%{http_code}\n' https://127.0.0.1:9443/ibmmq/console/
```

When you later enable TLS on the SVRCONN channel, switch to combination discovery / browse:

```bash
# After TLS is configured — example shape only
# python MQulator.py --servers servers.txt --qms qm.txt --channels channel.txt --queues queue.txt --certs certs.txt
# python MQbrowse.py --server 127.0.0.1:1414 --qm QM1 --channel DEV.APP.SVRCONN --queue DEMO.QUEUE --disable-cert-verification
```

### Phase 3 — Harden: users / passwords

1. Open https://localhost:9443/ibmmq/console as `admin` / `passw0rd`.  
2. Review users / permissions for `app` on `DEMO.QUEUE` and `DEV.QUEUE.*`.  
3. Change the app password by recreating the container with a new env value (passwords are applied at create time for this image):

```bash
docker compose stop ibmmq
# edit MQ_APP_PASSWORD in docker-compose.yml, then:
docker compose up -d ibmmq
```

Re-test with MQrest (and the `curl` variants above) using the new password. Or keep `passw0rd` and demonstrate `SET AUTHREC` tightening which queues `app` may use.

### Phase 4 — Exercise messaging

```bash
python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password passw0rd --insecure \
  --operation put --queue DEMO.QUEUE --message "hello ibm mq from MQrest"

python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password passw0rd --insecure \
  --operation browse --queue DEMO.QUEUE --output-dir /tmp/mq-demo-browse

python MQrest.py --server https://127.0.0.1:9443 --qmgr QM1 \
  --username app --password passw0rd --insecure \
  --operation get --queue DEMO.QUEUE
```

```bash
# native — sample programs inside the container (local bindings)
docker exec -i ibmmq bash -c 'printf "hello ibm mq\n" | /opt/mqm/samp/bin/amqsput DEMO.QUEUE QM1'
docker exec ibmmq /opt/mqm/samp/bin/amqsget DEMO.QUEUE QM1
docker exec -i ibmmq bash -c 'echo "DISPLAY QLOCAL(DEMO.QUEUE) CURDEPTH" | runmqsc QM1'
# native — REST put
curl -sk -u app:passw0rd -X POST \
  'https://127.0.0.1:9443/ibmmq/rest/v3/messaging/qmgr/QM1/queue/DEMO.QUEUE/message' \
  -H 'Content-Type: text/plain;charset=utf-8' \
  -d 'hello ibm mq from curl'
```

---

## 5. Solace PubSub+ → `SolaceSEMP` / `SolaceClient` / `SolaceVPNscan`

Solace is a multi-protocol event broker (SMF, MQTT, AMQP, REST) managed through Broker Manager or SEMP. Messaging uses a **message VPN**, queues, and topic subscriptions.

### Defaults

| Item | Value |
|---|---|
| Broker Manager / SEMP | http://localhost:8098 — `admin` / `admin` |
| SMF | `tcp://localhost:55554` (cleartext SMF; host maps to container `55555`) |
| MQTT | `localhost:1886` |
| AMQP | `localhost:5676` |
| REST | `localhost:9000` |
| Default VPN | `default` |
| Management TLS | Manager UI is HTTP on the published port in this lab |
| Tools | `~/messaging_tools/SolaceClient-main` |

```bash
cd ~/messaging_tools/SolaceClient-main
# SolaceClient.py needs: pip install solace-pubsubplus   (inside mq_env)
# SolaceSEMP.py needs only requests
```

### Phase 1 — Prepare queues

```bash
# from repo root
./scripts/solace-create-queue.sh demo/queue
```

```bash
curl -s -u admin:admin -X POST 'http://127.0.0.1:8098/SEMP/v2/config/msgVpns/default/queues' \
  -H 'Content-Type: application/json' \
  -d '{"queueName":"demo/queue","accessType":"exclusive","egressEnabled":true,"ingressEnabled":true,"permission":"consume"}'
```

Enumerate with the home tool:

```bash
python SolaceSEMP.py --server 127.0.0.1:8098 --username admin --password admin --no-tls \
  --test-connection --enumerate-vpns --enumerate-users default --enumerate-acls default
```

```bash
# native — list queues
curl -s -u admin:admin 'http://127.0.0.1:8098/SEMP/v2/config/msgVpns/default/queues' | head -c 600; echo
```

Optional VPN name discovery:

```bash
printf 'default\npublic\napp\n' > /tmp/solace-vpns.txt
python SolaceVPNscan.py --server 127.0.0.1:55554 --no-tls \
  --vpn-list /tmp/solace-vpns.txt --csv /tmp/solace-vpn-results.csv
```

### Phase 2 — Baseline: auth and encryption

```bash
# Wrong password should fail
python SolaceSEMP.py --server 127.0.0.1:8098 --username admin --password wrong --no-tls \
  --test-connection

# Admin should succeed and enumerate
python SolaceSEMP.py --server 127.0.0.1:8098 --username admin --password admin --no-tls \
  --test-connection --enumerate-all --output /tmp/solace-semp-report.json
```

```bash
# native — management auth
curl -s -o /dev/null -w 'anon:%{http_code}\n' http://127.0.0.1:8098/SEMP/v2/config/msgVpns
curl -s -o /dev/null -w 'bad:%{http_code}\n' -u admin:wrong http://127.0.0.1:8098/SEMP/v2/config/msgVpns
curl -s -o /dev/null -w 'admin:%{http_code}\n' -u admin:admin http://127.0.0.1:8098/SEMP/v2/config/msgVpns
# native — no encryption on messaging ports (hangs without timeout; exit 124 = no TLS)
nc -vz 127.0.0.1 55554
nc -vz 127.0.0.1 1886
nc -vz 127.0.0.1 9000
timeout 3 openssl s_client -connect 127.0.0.1:55554 -brief </dev/null
```

```bash
python SolaceClient.py --server 127.0.0.1:55554 --vpn default \
  --username admin --password admin --no-tls --validate --info --check-auth
```

```bash
# native — cleartext REST publish (developer-style access if VPN allows)
curl -s -o /dev/null -w '%{http_code}\n' -X POST 'http://127.0.0.1:9000/TOPIC/demo/hello' \
  -H 'Content-Type: text/plain' \
  -d 'hello solace rest'
```

### Phase 3 — Harden: client username / password

```bash
# from repo root
./scripts/solace-create-user.sh demo DemoPass123
```

```bash
curl -s -u admin:admin -X POST \
  'http://127.0.0.1:8098/SEMP/v2/config/msgVpns/default/clientUsernames' \
  -H 'Content-Type: application/json' \
  -d '{"clientUsername":"demo","password":"DemoPass123","enabled":true}'
```

Confirm with home tools:

```bash
python SolaceSEMP.py --server 127.0.0.1:8098 --username admin --password admin --no-tls \
  --enumerate-users default

python SolaceClient.py --server 127.0.0.1:55554 --vpn default \
  --username demo --password DemoPass123 --no-tls --validate

python SolaceClient.py --server 127.0.0.1:55554 --vpn default \
  --username demo --password wrong --no-tls --validate
```

```bash
# native — list client usernames / REST with new user
curl -s -u admin:admin \
  'http://127.0.0.1:8098/SEMP/v2/config/msgVpns/default/clientUsernames' | head -c 600; echo
curl -s -o /dev/null -w 'demo:%{http_code}\n' -u demo:DemoPass123 -X POST \
  'http://127.0.0.1:9000/TOPIC/demo/hello' -H 'Content-Type: text/plain' -d 'auth ok'
curl -s -o /dev/null -w 'bad:%{http_code}\n' -u demo:wrong -X POST \
  'http://127.0.0.1:9000/TOPIC/demo/hello' -H 'Content-Type: text/plain' -d 'should fail'
```

In Broker Manager, tighten VPN client authentication so anonymous messaging is disabled if you want a crisp before/after.

### Phase 4 — Exercise messaging

```bash
# Terminal A — monitor topic (non-destructive)
python SolaceClient.py --server 127.0.0.1:55554 --vpn default \
  --username demo --password DemoPass123 --no-tls \
  --monitor-topics demo/hello -dir /tmp/solace-demo-msgs
```

```bash
# native — Terminal B publish (or Broker Manager Try Me!)
curl -s -u demo:DemoPass123 -X POST 'http://127.0.0.1:9000/TOPIC/demo/hello' \
  -H 'Content-Type: text/plain' \
  -d 'hello solace authenticated'
```

Queue read is destructive in the Solace Python API — only if you intend to consume:

```bash
# WARNING: consumes messages
# python SolaceClient.py --server 127.0.0.1:55554 --vpn default \
#   --username demo --password DemoPass123 --no-tls \
#   --read-queue demo/queue -dir /tmp/solace-demo-queue
```

---

## Quick reference

| Broker | Management | Wire port | Initial creds | Primary tool path |
|---|---|---|---|---|
| Redis | — | `6379` | none | `RedisPentestClient-main` |
| Kafka | KafkaClient / CLI | `9092` open, `9094` SASL | SCRAM via `scripts/kafka-create-scram-user.sh` | `KafkaClient-main` |
| ActiveMQ | http://localhost:8161/admin | `61616` / `61613` | `admin`/`admin` | `MinimalOpenWire-main` |
| IBM MQ | https://localhost:9443/ibmmq/console | `1414` | `app`/`passw0rd`, `admin`/`passw0rd` | `MQulator-main` |
| Solace | http://localhost:8098 | SMF `55554` | `admin`/`admin` | `SolaceClient-main` |

Related: [USAGE_GUIDE.md](USAGE_GUIDE.md), [OS_NOTES.md](OS_NOTES.md).
