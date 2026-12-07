# Terraform + Docker: Flask and Redis with persistent data

**Option 2: Persistent Application Database**

A small Flask app counts page visits in Redis. Terraform creates both containers, a user-defined
Docker network, and a named volume for Redis. Redis runs with append-only persistence (AOF), so if
the Redis container is lost, `terraform apply` brings it back and the counter is still there.

Why it matters: in production the app containers are disposable but the database is not. Keeping
the data on a volume, separate from the container, and letting Terraform rebuild the container from
code is a common way to recover from a crashed or replaced database without losing data.

## What Terraform creates

- `flask-redis-net`: user-defined bridge network for both containers
- `redis-data`: named volume mounted at `/data` in Redis (holds the AOF files)
- `redis`: Redis 7 with `--appendonly yes`, no port published to the host
- `flask-app`: the Flask app (built from `app/`), connects to Redis using the hostname `redis`,
  published on `127.0.0.1:8000` only

App endpoints: `/` increments and returns the counter, `/count` reads it, `/health` checks the
Redis connection and that AOF is on.

## Deploy

Requires Terraform and Docker.

```bash
terraform version
docker version
docker ps

terraform init
terraform fmt
terraform validate
terraform plan
terraform apply

docker ps
docker network inspect flask-redis-net
```

If port 8000 is taken, run `export TF_VAR_app_host_port=8081` first. Terraform and `test.sh` both use it.

## Test

```bash
curl http://localhost:8000/health
curl http://localhost:8000/
./test.sh
terraform plan     # should say: No changes
```

`test.sh` checks that Flask reaches Redis by name, sends 5 requests, deletes the Redis container,
runs `terraform apply` to recreate it, and confirms the counter has the same value afterwards.
It exits with a nonzero code if any step fails.

## Destroy

```bash
terraform destroy
```

## Files

- `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`: Terraform configuration
- `app/`: Flask app, `requirements.txt`, `Dockerfile`
- `test.sh`: connectivity and persistence test
