# Windows, macOS, and Linux notes

The images are Linux containers. They run on all three desktop OSes through Docker. What changes is the **host**: which ports are already taken, how Docker is installed, and which Python is available for optional client tools.

The container processes keep their normal ports. Only the **left-hand side** of `-p HOST:CONTAINER` is adjusted when the host cannot use that number.

## Install Docker

| OS | What to install |
|---|---|
| Linux | Docker Engine and the Compose plugin. Add your user to the `docker` group, then log out and back in. |
| macOS | Docker Desktop. Apple Silicon (M1/M2/M3/M4) is supported. |
| Windows | Docker Desktop with the WSL 2 backend. Run commands in PowerShell, Windows Terminal, or Git Bash. `start.sh` is a Bash script, so use Git Bash or WSL for that script. `docker compose` works in PowerShell. |

Give Docker about **6–8 GB RAM** for `messaging-lab`, and more if you also start Solace, IBM MQ, or the full Compose stack.

## Host ports chosen to avoid OS conflicts

| Service | Inside the container | On the host | Why the host port differs |
|---|---|---|---|
| SimpleMQ | `5000` | **`5001`** | macOS AirPlay Receiver uses `5000` |
| Solace SMF | `55555` | **`55554`** | macOS blocks `55555` |
| Solace MQTT | `1883` | `1886` | ActiveMQ keeps `1883` |
| Solace AMQP | `5672` | `5676` | ActiveMQ keeps `5672` |
| Solace Broker Manager | `8080` | `8098` | Pulsar in the Compose stack uses `8080` |
| RabbitMQ AMQP | `5672` | `5675` | ActiveMQ keeps `5672` |

If a host port is still taken, change only the left side, for example `-p 5002:5000`.

### macOS AirPlay and port 5000

System Settings → General → AirDrop & Handoff → AirPlay Receiver can listen on port **5000**. A container published as `-p 5000:5000` then fails with “port is already allocated,” or a client hits AirPlay instead of SimpleMQ.

Use **http://localhost:5001**. The process inside the container is still on port 5000.

### macOS and Solace port 55555

Solace’s own docs tell macOS users to publish SMF as `-p 55554:55555`. This project uses **55554** on every OS so the same command works on Windows, Linux, and Mac.

### Other host software that often takes a broker port

| Port | Typical owner |
|---|---|
| `6379` | A Redis installed on the machine (package, Homebrew, or Memurai on Windows) |
| `5672` | Another AMQP broker |
| `1883` | Another MQTT broker |
| `9092` | Another Kafka |
| `8080` | A local web app or Pulsar |

Stop that program or map a different host port. On Linux, a broken Docker bridge can also make every published port look open and then time out. See [TROUBLESHOOTING_AVAHI_DOCKER.md](TROUBLESHOOTING_AVAHI_DOCKER.md).

On Windows, Hyper-V sometimes reserves blocks of ports. List them with:

```powershell
netsh interface ipv4 show excludedportrange protocol=tcp
```

If the port you need is in that list, pick another host port.

## “amd64” warning on a Mac

`rcarioto/messaging-lab`, IBM MQ, and Solace images published today are **linux/amd64**. On an Apple Silicon Mac, Docker Desktop prints a notice similar to:

```text
WARNING: The requested image's platform (linux/amd64) does not match the detected host platform (linux/arm64/v8)
```

That is expected. Docker Desktop runs the image under emulation. The container can still start. It uses more CPU and starts more slowly than a native arm64 image. You do not need a different tag for local development.

If the container exits immediately on a Mac, confirm Docker Desktop is running and that virtualization is enabled. Rosetta in Docker Desktop settings can make amd64 containers faster, but it is optional.

## Python versions and virtual environments

Running the containers does **not** require Python on the host.

Optional sample scripts and separate client tools (Kafka, Redis, and similar) do. Those tools often depend on packages with native wheels, such as `confluent-kafka`. Wheel builds usually trail a brand-new Python release. A tool that declares “Python 3.14” will refuse to install on Python 3.15 even when 3.15 is the newest version on the machine.

Keep the newer Python as the default. Install 3.14 beside it and make a virtual environment with that interpreter only:

**macOS (Homebrew)**

```bash
brew install python@3.14
python3.14 -m venv ~/messaging-venv
source ~/messaging-venv/bin/activate
python -m pip install -r requirements.txt
```

**Windows**

```powershell
py install 3.14
py -3.14 -m venv $env:USERPROFILE\messaging-venv
.\messaging-venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

**Linux**

Use the distro package, pyenv, or the deadsnakes PPA so `python3.14` exists, then:

```bash
python3.14 -m venv ~/messaging-venv
source ~/messaging-venv/bin/activate
python -m pip install -r requirements.txt
```

`python` inside that activated environment is 3.14. The system `python3` outside it stays whatever the OS installed, including 3.15.

## Other differences that show up because the lab was built on Ubuntu

- **Shell scripts** (`start.sh`, tests) assume Bash. On Windows, run them from Git Bash or WSL, or skip them and use `docker compose`.
- **Shared memory.** Solace needs `--shm-size=1g` (Compose sets `shm_size: 1gb`). Docker Desktop on Mac and Windows honors that flag.
- **IBM MQ console.** https://localhost:9443/ibmmq/console uses a certificate generated inside the container. Browsers on every OS warn that it is not trusted. That warning is expected for this dev container.
- **Line endings.** If Git on Windows converts shell scripts to CRLF, Bash reports `$'\r': command not found`. Clone with `core.autocrlf` input, or run `dos2unix` on the script.
- **File permissions.** Named volumes are used for IBM MQ and Solace so a Mac or Windows bind-mount does not have to match the user id inside those images.
- **Linux only: Avahi on `docker0`.** See [TROUBLESHOOTING_AVAHI_DOCKER.md](TROUBLESHOOTING_AVAHI_DOCKER.md).
