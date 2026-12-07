variable "network_name" {
  description = "Name of the user-defined Docker network shared by both containers"
  type        = string
  default     = "flask-redis-net"
}

variable "app_host_port" {
  description = "Host port for the Flask app (bound to 127.0.0.1 only)"
  type        = number
  default     = 8000
}

variable "app_image" {
  description = "Prebuilt app image to deploy (e.g. flask-redis-app:<commit-sha>). Leave empty to build from app/"
  type        = string
  default     = ""
}

variable "redis_image" {
  description = "Redis image tag"
  type        = string
  default     = "redis:7-alpine"
}
