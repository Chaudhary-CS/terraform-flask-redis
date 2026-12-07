# Terraform + Docker: Flask and Redis with persistent data

[![CI/CD](https://github.com/Chaudhary-CS/terraform-flask-redis/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/Chaudhary-CS/terraform-flask-redis/actions/workflows/ci-cd.yml)

**Option 2: Persistent Application Database**, extended with a GitHub Actions CI/CD pipeline
(deployment environment: local Docker).

A small Flask app counts page visits in Redis. Terraform creates both containers, a user-defined
Docker network, and a named volume for Redis. Redis runs with append-only persistence (AOF), so if
the Redis container is lost, `terraform apply` brings it back and the counter is still there.

In real deployments the app containers can be thrown away and replaced, but the database data
can't. Keeping the data on a volume, separate from the container, and letting Terraform rebuild the
container from code is a common way to recover from a crashed or replaced database without losing data.

## What Terraform creates

- `flask-redis-net`: user-defined bridge network for both containers
- `redis-data`: named volume mounted at `/data` in Redis (holds the AOF files)
- `redis`: Redis 7 with `--appendonly yes`, no port published to the host
- `flask-app`: the Flask app, connects to Redis using the hostname `redis`, published on
  `127.0.0.1:8000` only. Locally Terraform builds its image from `app/`; in CI it uses the image the
  pipeline built (see below)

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

## CI/CD pipeline

`.github/workflows/ci-cd.yml` runs on every push and pull request to `main`, and can also be started
manually from the Actions tab (`workflow_dispatch`). It runs on a GitHub-hosted Ubuntu runner, and
Terraform's Docker provider deploys to that runner's Docker engine, so no secrets or cloud credentials
are needed.

1. Check out the repo, install Terraform, print tool versions
2. Check Python syntax, `docker build` the app image as `flask-redis-app:<commit-sha>`, smoke test it
3. `terraform init`, `fmt -check`, `validate`, `plan`, `apply`. The pipeline sets `TF_VAR_app_image` so
   Terraform deploys that image instead of building its own
4. Show the running containers, network and volume, and check that `flask-app` runs the image built in step 2
5. Run `test.sh` (results are also written to the run summary)
6. `terraform plan -detailed-exitcode` to confirm there is no drift
7. `terraform destroy` (always runs, so the runner is left clean)

## Files

- `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`: Terraform configuration
- `app/`: Flask app, `requirements.txt`, `Dockerfile`
- `test.sh`: connectivity and persistence test
- `.github/workflows/ci-cd.yml`: GitHub Actions pipeline
