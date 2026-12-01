# Messaging Lab — Usage Guide

Pull one Docker image and run the main message brokers locally for development and testing.

**Image:** [rcarioto/messaging-lab](https://hub.docker.com/r/rcarioto/messaging-lab) (`rcarioto/messaging-lab:latest`)

**Requirements:** Docker Engine (Linux) or Docker Desktop (Windows and macOS), with about **6–8 GB RAM** available to Docker.

This was developed on Ubuntu. Windows, macOS, and Linux can run the same images. Host port and Python differences are in **[OS_NOTES.md](OS_NOTES.md)**. SimpleMQ is published on host port **5001** because macOS AirPlay uses **5000**. Solace SMF is published on host port **55554** because macOS blocks **55555**.

For a step-by-step demo of IBM MQ, Solace, ActiveMQ, Kafka, and Redis (config + commands), see **[DEMO_GUIDE.md](DEMO_GUIDE.md)**.

---

## Quick start

```bash
docker pull rcarioto/messaging-lab:latest

# From a clone of this repo (recommended playground path — includes Kafka SASL on 9094):
# docker compose -f docker-compose.all-in-one.yml up -d --build

docker run --rm --name messaging-lab --shm-size=1g \
  -p 6379:6379 \
  -p 61616:61616 -p 61613:61613 -p 1883:1883 -p 5672:5672 -p 8161:8161 \
  -p 5675:5675 -p 15672:15672 \
  -p 9092:9092 -p 9094:9094 \
  -p 4222:4222 -p 8222:8222 \
  -p 5001:5000 -p 8086:8086 \
  rcarioto/messaging-lab:latest
```

Stop it with `Ctrl+C`, or if it was started detached (`-d`):

```bash
docker stop messaging-lab
```

If port `6379` is already in use (for example a host Redis), stop that service first or map Redis to another host port (e.g. `-p 6380:6379`).

---

## What is included

| Software | Role | Host port(s) | UI / notes |
|---|---|---|---|
| **Redis** | Cache / pub-sub | `6379` | `redis-cli -h localhost ping` |
| **ActiveMQ Classic** | JMS / multi-protocol broker | `61616` OpenWire, `61613` STOMP, `1883` MQTT, `5672` AMQP, `8161` console | http://localhost:8161/admin — `admin` / `admin` |
| **RabbitMQ** | AMQP broker | `5675` AMQP, `15672` management | http://localhost:15672 — `guest` / `guest` |
| **Kafka** (KRaft) | Streaming log | `9092` PLAINTEXT (open), `9094` SASL/SCRAM | Create users with `./scripts/kafka-create-scram-user.sh` — see DEMO_GUIDE |
| **NATS** | Lightweight messaging | `4222`, monitor `8222` | http://localhost:8222 |
| **SimpleMQ** demo | HTTP in-memory queue | `5001` | http://localhost:5001/health |
| **Hermes-style** demo | REST → Kafka | `8086` | http://localhost:8086/health |

RabbitMQ AMQP is on **5675** so ActiveMQ can use the standard AMQP port **5672**.

---

## How to test

### Redis
```bash
redis-cli -h localhost -p 6379 ping
redis-cli -h localhost -p 6379 PUBLISH demo "hello"
```

### RabbitMQ
```bash
curl -u guest:guest http://localhost:15672/api/overview
# AMQP clients: host=localhost port=5675
```

### ActiveMQ
```bash
curl -u admin:admin http://localhost:8161/admin/
# OpenWire: tcp://localhost:61616
# MQTT:    tcp://localhost:1883
```

### Kafka
```bash
docker exec messaging-lab kafka-topics.sh --bootstrap-server localhost:9092 --list
docker exec messaging-lab kafka-topics.sh --bootstrap-server localhost:9092 \
  --create --topic test --partitions 1 --replication-factor 1
docker exec messaging-lab bash -c \
  'echo "hello-kafka" | kafka-console-producer.sh --bootstrap-server localhost:9092 --topic test'
docker exec messaging-lab kafka-console-consumer.sh --bootstrap-server localhost:9092 \
  --topic test --from-beginning --timeout-ms 5000

# Create a SCRAM user, then produce on the SASL port (9094)
./scripts/kafka-create-scram-user.sh demo DemoPass123
docker exec messaging-lab bash -c '
echo "hello-scram" | kafka-console-producer.sh \
  --bootstrap-server localhost:9094 --topic test \
  --producer-property security.protocol=SASL_PLAINTEXT \
  --producer-property sasl.mechanism=SCRAM-SHA-256 \
  --producer-property sasl.jaas.config="org.apache.kafka.common.security.scram.ScramLoginModule required username=\"demo\" password=\"DemoPass123\";"
'
```

### Helper scripts (repo `scripts/`)

| Script | Purpose |
|---|---|
| `redis-set-password.sh` | Set/clear Redis `requirepass` |
| `kafka-create-scram-user.sh` | Create Kafka SCRAM user (port 9094) |
| `kafka-scram-produce.py` | SASL produce test |
| `activemq-create-user.sh` | Add ActiveMQ user + enable JAAS |
| `ibmmq-create-demo-queue.sh` | Create IBM MQ queue + grant `app` |
| `solace-create-queue.sh` | Create Solace queue (SEMP) |
| `solace-create-user.sh` | Create Solace client username (SEMP) |
| `demo-reset.sh` | Wipe containers/volumes/lab image for a clean demo restart |

### NATS
```bash
curl -s http://localhost:8222/varz | head
# Clients: nats://localhost:4222
```

### SimpleMQ
```bash
curl -s http://localhost:5001/health
curl -s -X POST http://localhost:5001/send \
  -H 'Content-Type: application/json' \
  -d '{"queue":"demo","message":"hi"}'
curl -s http://localhost:5001/receive/demo
```

### Hermes-style (REST → Kafka)
```bash
curl -s http://localhost:8086/health
curl -s -X POST http://localhost:8086/topics/demo \
  -H 'Content-Type: application/json' \
  -d '{"message":"hello from hermes"}'
```

---

## Solace PubSub+ Standard

Solace is **not** inside `rcarioto/messaging-lab`. It is Solace’s own container, `solace/solace-pubsub-standard`, started the same way as IBM MQ.

MQTT, AMQP, and the Broker Manager use alternate **host** ports so they do not take ActiveMQ’s `1883`/`5672` or Pulsar’s `8080`.

```bash
docker compose up -d solace
```

Or without the rest of the stack:

```bash
docker run -d --name solace --shm-size=1g \
  --env username_admin_globalaccesslevel=admin \
  --env username_admin_password=admin \
  -p 55554:55555 -p 8008:8008 -p 8000:8000 \
  -p 1886:1883 -p 5676:5672 -p 9000:9000 \
  -p 2222:2222 -p 8098:8080 \
  solace/solace-pubsub-standard:latest
```

| Item | Value |
|---|---|
| SMF | `localhost:55554` |
| MQTT | `localhost:1886` |
| AMQP | `localhost:5676` |
| WebSocket | `localhost:8008` |
| MQTT over WebSocket | `localhost:8000` |
| REST | `localhost:9000` |
| CLI (SSH) | `localhost:2222` |
| Broker Manager | http://localhost:8098 |
| Login | `admin` / `admin` |

The first start can take a few minutes. Solace also needs about 1 GB of shared memory (`shm_size`).

---

## IBM MQ Advanced for Developers

IBM MQ is **not** inside `rcarioto/messaging-lab`. IBM’s developer license does not allow republishing that image, so this project starts IBM’s own container from the IBM Container Registry.

It can run next to `messaging-lab`. Starting it accepts the IBM MQ Advanced for Developers license (`LICENSE=accept`). That license is for development use on a developer machine.

```bash
docker compose up -d ibmmq
```

Or without cloning the rest of the stack:

```bash
docker run -d --name ibmmq \
  --env LICENSE=accept \
  --env MQ_QMGR_NAME=QM1 \
  --env MQ_ADMIN_USER=admin \
  --env MQ_ADMIN_PASSWORD=passw0rd \
  --env MQ_APP_USER=app \
  --env MQ_APP_PASSWORD=passw0rd \
  -p 1414:1414 \
  -p 9443:9443 \
  icr.io/ibm-messaging/mq:latest
```

| Item | Value |
|---|---|
| Queue manager | `QM1` |
| Listener | `localhost:1414` |
| Channel | `DEV.APP.SVRCONN` |
| Sample queue | `DEV.QUEUE.1` |
| Web console | https://localhost:9443/ibmmq/console |
| Admin | `admin` / `passw0rd` |
| App user | `app` / `passw0rd` |

---

## Full multi-container stack

This GitHub repo also defines a Docker Compose layout that runs a larger set of brokers as individual containers (Pulsar, RocketMQ, EMQX, Artemis, DDS demos, and more). It needs about **8 GB+ RAM**.

You do **not** need to pull `rcarioto/messaging-lab` for this path. Clone the repo and let Compose pull/build service images:

```bash
git clone https://github.com/rcarioto/Messaging-Docker-Project.git
cd Messaging-Docker-Project
docker compose pull
docker compose up -d --build
```

See `README.md` and `QUICK_START.md` for service URLs and credentials.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| Port already allocated | Stop the conflicting host process, or change the left-hand side of `-p HOST:CONTAINER` |
| Container unhealthy / OOM | Give Docker more RAM (6–8 GB+); check `docker logs messaging-lab` |
| `permission denied` on Docker socket | Add your user to the `docker` group, then re-login |
| Wrong Docker context | `docker context use default` |
| Host tools timeout / “connection reset” on Redis, Kafka, etc., while `docker exec` works | Often a broken `docker0` bridge caused by Avahi — see **[TROUBLESHOOTING_AVAHI_DOCKER.md](TROUBLESHOOTING_AVAHI_DOCKER.md)** |

```bash
docker logs messaging-lab
docker exec messaging-lab supervisorctl status
```
