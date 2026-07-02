# RxSoft Docker

Dockerized development and production environment for the RxSoft monorepo.

## Prerequisites

- Docker Engine 24+ with Compose v2 plugin
- Git
- ~8 GB free RAM (for all services simultaneously)

## Repository layout

This folder (`rxsoft-docker`) lives alongside the project repos:

```
~/rxsoft/
├── rxsoft-backend/
├── rxsoft-admin-3/
├── conversation-engine/
├── healthcare-concepts/
├── healthcare-interoperability-switch/
├── rxsoft-lis-backend/
├── rxsoft-mobile/          (not dockerized — Android native)
└── rxsoft-docker/          ← THIS REPO
    ├── docker-compose.yml
    ├── docker-compose.prod.yml
    ├── Dockerfile.*
    ├── run-dev.sh
    ├── run-prod.sh
    └── INSTRUCTIONS.md
```

The scripts auto-clone missing repos on first run.  
**Update the repo URLs** in `run-dev.sh` and `run-prod.sh` before first use.

## File index

```
docker/
├── docker-compose.yml              # Dev mode
├── docker-compose.prod.yml         # Prod mode
├── Dockerfile.* (x6)               # Multi-stage builds
├── nginx-default.conf              # Nginx config for admin SPA
├── run-dev.sh                      # Dev launcher (pull | up | down | stop | …)
├── run-prod.sh                     # Prod launcher (pull | build | up | down | …)
├── backup.sh                       # Backup PostgreSQL + MongoDB to local + S3
├── restore.sh                      # Restore from local or S3 backup
├── crontab.example                 # Cron schedule for automated backups
└── INSTRUCTIONS.md
```

## Port map

| Service                       | Internal | Dev host   | Prod host |
|-------------------------------|----------|------------|-----------|
| rxsoft-backend                | 8080     | `:8000`    | `:8000`   |
| conversation-engine           | 8090     | `:8001`    | `:8001`   |
| rxsoft-lis-backend            | 8091     | `:8002`    | `:8002`   |
| healthcare-interop            | 3000     | `:8003`    | `:8003`   |
| healthcare-concepts           | 3011     | `:8004`    | `:8004`   |
| rxsoft-admin                  | 80       | `:8080`    | `:80`     |
| Adminer (PG admin)            | 8080     | `:8081`    | `:8081`   |
| Mongo-express (Mongo admin)   | 8081     | `:8082`    | `:8082`   |
| MongoDB                       | 27017    | `:27017`   | `:27017`  |
| PostgreSQL                    | 5432     | `:5432`    | `:5432`   |

On a VPS in production, `:80` is standard HTTP. Map `:8080` in dev to avoid conflicts.

## Dev mode (hot-reload)

```bash
cd ~/rxsoft/rxsoft-docker

# Start everything (pulls repos first)
./run-dev.sh

# Start a single service
./run-dev.sh up rxsoft-backend

# Stop containers (keeps them for restart)
./run-dev.sh stop

# Stop + remove containers
./run-dev.sh down

# Restart
./run-dev.sh restart rxsoft-lis-backend

# Watch logs
./run-dev.sh logs rxsoft-admin

# Check status
./run-dev.sh ps

# Git pull only (no docker action)
./run-dev.sh pull
```

Dev mode mounts source code from sibling directories and runs `yarn start:dev` / `npm run start:dev` inside the container. Changes to source are live-reloaded.

### First-time database setup

Databases initialize automatically on first `up`:
- **PostgreSQL**: Creates databases on first connection. Run seeds manually:
  ```bash
  docker exec rxsoft-backend yarn seed
  docker exec rxsoft-lis-backend npm run seed
  ```
- **MongoDB**: Replica set initialized by the `mongo-init` container. Conversation engine seeds on startup if `SEED_ON_STARTUP=true`.

## Production mode

```bash
cd ~/rxsoft/rxsoft-docker

# Full deploy: pull + build + start
./run-prod.sh

# Rebuild only
./run-prod.sh build rxsoft-backend

# Restart with new image
./run-prod.sh up rxsoft-backend
```

Production uses multi-stage Dockerfiles (`node:22-slim` final images, ~250 MB each) and runs pre-built artifacts.

## Memory limits

Each service has `mem_limit` set in docker-compose:

| Service                       | Limit |
|-------------------------------|-------|
| MongoDB                       | 512 MB |
| PostgreSQL                    | 512 MB |
| rxsoft-backend                | 1 GB  |
| rxsoft-lis-backend            | 256 MB |
| conversation-engine           | 1 GB  |
| healthcare-concepts           | 256 MB |
| healthcare-interop            | 256 MB |
| rxsoft-admin (dev)            | 512 MB |
| rxsoft-admin (prod — nginx)   | 128 MB |

Adjust in the compose files if needed.

## Selective startup (ENABLED_SERVICES)

Control which services start via the `ENABLED_SERVICES` env var:

```bash
# Start only DBs + one backend (fits ~1 GB RAM)
ENABLED_SERVICES="postgres mongodb rxsoft-backend" ./run-dev.sh up

# Start only the frontend
ENABLED_SERVICES="rxsoft-admin" ./run-dev.sh up

# Start only databases (for maintenance)
ENABLED_SERVICES="postgres mongodb" ./run-dev.sh up

# Prod equivalent
ENABLED_SERVICES="postgres mongodb rxsoft-backend" ./run-prod.sh up
```

`depends_on` chains are transitive — requesting `rxsoft-backend` also starts its dependencies (`postgres`, `mongodb`).

### Admin tools (optional)

Adminer (PostgreSQL UI) and Mongo-express (MongoDB UI) are defined with `profiles: ["tools"]`, so they are **not started by default**. Launch them explicitly:

```bash
ENABLED_SERVICES="adminer"   ./run-dev.sh up
ENABLED_SERVICES="mongo-express" ./run-dev.sh up
ENABLED_SERVICES="adminer mongo-express" ./run-dev.sh up

# Or directly via docker compose
docker compose up -d adminer
```

- Adminer: http://localhost:8081 — system: PostgreSQL, server: `postgres`, user: `postgres`, password: `postgres`
- Mongo-express: http://localhost:8082 — auto-connected to `mongodb`

To persist: create `docker/.env` (already in `.gitignore`):
```
ENABLED_SERVICES=postgres mongodb rxsoft-backend conversation-engine
```

## Nginx admin (prod)

The production frontend serves via nginx:alpine with gzip compression, one-year cache for static assets, and SPA fallback routing.

## Backups

### Manual backup

```bash
# Local backup (default: /var/backups/rxsoft/)
sudo ./backup.sh

# Local + S3
sudo S3_BUCKET=s3://rxsoft-backups-prod ./backup.sh
```

Creates a timestamped archive (`rxsoft-20260101_030000.tar.gz`) containing:
- PostgreSQL: `rxsoft.dump`, `lis.dump` (pg_dump custom format)
- MongoDB: `conversation_engine.archive`, `apm_campaign.archive` (mongodump archive)

### Scheduled start/stop (cron)

Save money on EC2 by running only during business hours:

```bash
# Install cron (starts 7 AM, stops 10 PM weekdays)
crontab crontab.example

# Or deploy to /etc/cron.d/
sudo cp crontab.example /etc/cron.d/rxsoft
```

The `start` command launches services without git pull or build (fast).  
The `stop` command pauses containers (`docker compose stop`) — they resume instantly on next `start`.

Customize in `crontab.example`:
```
# Example: start at 6 AM, stop at midnight, every day
0 6 * * * /opt/rxsoft-docker/run-dev.sh start
0 0 * * * /opt/rxsoft-docker/run-dev.sh stop
```

### Automated backup (cron)

```bash
# Add daily backup at 3 AM to the same crontab
crontab crontab.example
```

Edit to set your `S3_BUCKET` if S3 upload is desired.

### Restore

```bash
# List available backups
./restore.sh list

# Restore a specific archive
./restore.sh rxsoft-20260101_030000.tar.gz

# Download latest from S3 + restore
S3_BUCKET=s3://rxsoft-backups-prod ./restore.sh pull
```

### IAM policy for S3 backup bucket

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:PutObject", "s3:GetObject", "s3:ListBucket"],
      "Resource": ["arn:aws:s3:::rxsoft-backups-prod", "arn:aws:s3:::rxsoft-backups-prod/*"]
    }
  ]
}
```

## EC2 deployment

### Minimum instance sizes

| Instance | vCPU | RAM | Works for |
|---|---|---|---|
| **t3.small** | 2 | 2 GB | Subset only: `ENABLED_SERVICES="postgres mongodb rxsoft-backend"` |
| **t3.medium** | 2 | 4 GB | Full stack (recommended minimum) |
| t3.large | 2 | 8 GB | Full stack with headroom |

### Prerequisites on EC2

```bash
# Install Docker
sudo yum install -y docker
sudo systemctl enable --now docker
sudo usermod -aG docker ec2-user

# Install AWS CLI (for S3 backups)
sudo yum install -y aws-cli

# Clone the docker repo
cd /opt && sudo git clone git@github.com:johnehealthwares/rxsoft-docker.git
sudo chown -R ec2-user:ec2-user /opt/rxsoft-docker
```

The run scripts auto-clone sibling project repos on first `./run-prod.sh`.

## Not included

`rxsoft-mobile` is a native Android app (Kotlin/Jetpack Compose) and cannot be dockerized.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| MongoDB connection refused | Replica set not initialized | `docker compose logs mongo-init` to check |
| `ECONNREFUSED` on service names in prod | Startup order race | Services auto-retry; check `docker compose logs` |
| Permission denied on mongo-keyfile | Wrong file mode | `chmod 600 docker/mongo-keyfile` |
| `yarn install` fails with corepack | Corepack not enabled in container | Already handled in command — check image has corepack |
| Port conflict on host | Another process uses the port | Change left side of `ports:` mapping |
