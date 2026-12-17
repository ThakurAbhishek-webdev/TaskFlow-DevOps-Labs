terraform {
  required_version = ">= 1.9.0"
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "jwt_secret" {
  type      = string
  sensitive = true
}

variable "environment_label" {
  type    = string
  default = "lab3"
}

variable "web_port" {
  type    = number
  default = 8082
}

locals {
  db_user = "taskflow_user"
  db_name = "taskflow"
}

resource "docker_network" "app" {
  name   = "taskflow-tf-net"
  driver = "bridge"
}

resource "docker_image" "postgres" {
  name         = "postgres:16-alpine"
  keep_locally = true
}

resource "docker_image" "redis" {
  name         = "redis:7-alpine"
  keep_locally = true
}

resource "docker_image" "backend" {
  name         = "localhost:5000/ssed-backend:1.0.0"
  keep_locally = true
}

resource "docker_image" "frontend" {
  name         = "localhost:5000/ssed-frontend:1.0.0"
  keep_locally = true
}

resource "docker_volume" "database" {
  name = "taskflow-tf-data"
}

resource "docker_container" "postgres" {
  name  = "taskflow-tf-postgres"
  image = docker_image.postgres.image_id
  env = [
    "POSTGRES_DB=${local.db_name}",
    "POSTGRES_USER=${local.db_user}",
    "POSTGRES_PASSWORD=${var.db_password}"
  ]
  networks_advanced {
    name    = docker_network.app.name
    aliases = ["postgres"]
  }
  volumes {
    volume_name    = docker_volume.database.name
    container_path = "/var/lib/postgresql/data"
  }
  volumes {
    host_path      = abspath("${path.module}/../backend/db/init.sql")
    container_path = "/docker-entrypoint-initdb.d/init.sql"
    read_only      = true
  }
}

resource "docker_container" "redis" {
  name  = "taskflow-tf-redis"
  image = docker_image.redis.image_id
  networks_advanced {
    name    = docker_network.app.name
    aliases = ["redis"]
  }
}

resource "docker_container" "backend" {
  name  = "taskflow-tf-backend"
  image = docker_image.backend.image_id
  env = [
    "DATABASE_URL=postgresql://${local.db_user}:${var.db_password}@postgres:5432/${local.db_name}",
    "REDIS_URL=redis://redis:6379",
    "JWT_SECRET=${var.jwt_secret}",
    "PORT=3000"
  ]
  networks_advanced {
    name    = docker_network.app.name
    aliases = ["backend"]
  }
  depends_on = [docker_container.postgres, docker_container.redis]
}

resource "docker_container" "frontend" {
  name  = "taskflow-tf-frontend"
  image = docker_image.frontend.image_id
  networks_advanced {
    name = docker_network.app.name
  }
  ports {
    internal = 80
    external = var.web_port
    ip       = "127.0.0.1"
  }
  labels {
    label = "environment"
    value = var.environment_label
  }
  depends_on = [docker_container.backend]
}

output "app_url" {
  value = "http://localhost:${var.web_port}"
}
