output "app_url" {
  description = "URL of the Flask app"
  value       = "http://localhost:${var.app_host_port}"
}

output "network_name" {
  value = docker_network.app_net.name
}

output "redis_volume" {
  value = docker_volume.redis_data.name
}
