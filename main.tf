locals {
  app_dir = "${path.module}/app"

  # Rebuild the Flask image whenever any file in app/ changes
  app_src_hash = sha1(join("", [for f in sort(fileset(local.app_dir, "*")) : filesha1("${local.app_dir}/${f}")]))
}

# ---------- Network ----------
resource "docker_network" "app_net" {
  name   = var.network_name
  driver = "bridge"
}

# ---------- Storage ----------
# Named volume that holds Redis' append-only file, so data outlives the container
resource "docker_volume" "redis_data" {
  name = "redis-data"
}

# ---------- Images ----------
resource "docker_image" "redis" {
  name         = var.redis_image
  keep_locally = true
}

# By default Terraform builds the app image from app/. When app_image is set (the CI pipeline
# passes the image it just built, tagged with the commit SHA), Terraform deploys that image as is.
resource "docker_image" "app" {
  name         = var.app_image != "" ? var.app_image : "flask-redis-app:latest"
  keep_locally = var.app_image != ""

  dynamic "build" {
    for_each = var.app_image == "" ? [1] : []
    content {
      context = local.app_dir
    }
  }

  triggers = {
    src_hash = local.app_src_hash
  }
}

# ---------- Containers ----------
resource "docker_container" "redis" {
  name    = "redis"
  image   = docker_image.redis.image_id
  restart = "unless-stopped"

  # Append-only persistence: every write is logged to /data/appendonlydir
  command = ["redis-server", "--appendonly", "yes", "--appendfsync", "everysec"]

  networks_advanced {
    name = docker_network.app_net.name
  }

  volumes {
    volume_name    = docker_volume.redis_data.name
    container_path = "/data"
  }
}

resource "docker_container" "app" {
  name    = "flask-app"
  image   = docker_image.app.image_id
  restart = "unless-stopped"

  # Flask finds Redis by container name via Docker's embedded DNS, never by IP
  env = [
    "REDIS_HOST=${docker_container.redis.name}",
    "REDIS_PORT=6379",
  ]

  networks_advanced {
    name = docker_network.app_net.name
  }

  # Only the app is published, and only on loopback. Redis has no host port.
  ports {
    internal = 5000
    external = var.app_host_port
    ip       = "127.0.0.1"
  }
}
