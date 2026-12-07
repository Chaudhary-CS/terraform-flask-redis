# Terraform + Docker: Persistent Flask/Redis App

**Selected option:** Option 2 – Persistent Application Database (Flask + Redis)

A Flask web app counts visits in Redis. Terraform provisions both containers, a user-defined
Docker network, and a named volume. Redis runs with append-only file (AOF) persistence on that
volume, so the data survives when the database container is destroyed and recreated.

**Industry relevance:** stateless app tiers are disposable, but the data tier must survive
crashes, redeploys, and image upgrades. Separating container lifecycle from data lifecycle
(named volume + AOF) and letting Terraform restore the desired state is how production teams
recover from a lost database container without losing data.

## Architecture

```
 host 127.0.0.1:8000
        │
 ┌──────▼──────┐   flask-redis-net (bridge)   ┌───────────────┐
 │  flask-app  │ ───── redis:6379 (by name) ─▶│     redis     │
 │  Flask +    │                              │ appendonly=yes│
 │  gunicorn   │                              └──────┬────────┘
 └─────────────┘                                     │ /data
                                             named volume: redis-data
```

| Resource | Purpose |
|---|---|
| `docker_network.app_net` | User-defined bridge network `flask-redis-net` |
| `docker_volume.redis_data` | Named volume `redis-data` holding Redis' AOF files |
| `docker_container.redis` | Redis 7, AOF enabled, **no host port** |
| `docker_container.app` | Flask app, reaches Redis via hostname `redis`, published on `127.0.0.1:8000` only |
| `docker_image.app` | Built from `app/`, rebuilt automatically when source files change |

Endpoints: `/` (increment and return the counter), `/count` (read only), `/health` (Redis reachability and AOF status).

## Prerequisites

Terraform ≥ 1.5 and Docker running locally.

```bash
terraform version
docker version
docker ps
```

## Deploy

```bash
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply

docker ps
docker network inspect flask-redis-net
```

If port 8000 is already in use, set another one before deploying. Both Terraform and `test.sh` read it:

```bash
export TF_VAR_app_host_port=8081
```

## Test

```bash
curl http://localhost:8000/health
curl http://localhost:8000/
./test.sh
```

`test.sh` verifies, and exits nonzero on any failure:

1. Flask reaches Redis by hostname and AOF persistence is on (`/health`).
2. `redis` resolves through Docker DNS inside `flask-app` and answers `PING`.
3. Five requests increment the counter.
4. The Redis container is removed (`docker rm -f redis`).
5. `terraform apply` recreates it.
6. The counter has the same value as before and keeps counting.

After the test, `terraform plan` reports **No changes**.

## Destroy

```bash
terraform destroy
```

## Files

```
main.tf          network, volume, images, containers
variables.tf     network name, host port, Redis image
outputs.tf       app URL, network and volume names
versions.tf      Terraform and Docker provider versions
app/             Flask app, requirements, Dockerfile
test.sh          automated networking and persistence test
```
