terraform {
  required_version = ">= 1.5.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.170"
    }
  }
}

provider "yandex" {
  zone = "ru-central1-d"
  # YC_TOKEN, YC_CLOUD_ID and YC_FOLDER_ID are read from environment.
}

locals {
  subnet_id  = "fl8mi9kv9s48f8sgkqls"
  network_id = "enptp2jhieeglcmsm453"
  image_id   = "fd8e2h8kd8euaq14ugvh"
  ssh_key    = trimspace(file(pathexpand("~/.ssh/id_ed25519.pub")))
}

resource "yandex_vpc_security_group" "nginx" {
  name       = "netology-ha-nginx-sg"
  network_id = local.network_id

  ingress {
    description    = "HTTP traffic from clients and network load balancer"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description    = "NLB health checks"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["198.18.235.0/24", "198.18.248.0/24"]
  }

  egress {
    description    = "Package installation and updates"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance" "web" {
  count       = 2
  name        = "netology-ha-web-${count.index + 1}"
  hostname    = "netology-ha-web-${count.index + 1}"
  zone        = "ru-central1-d"
  platform_id = "standard-v3"

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = local.image_id
      type     = "network-hdd"
      size     = 10
    }
  }

  network_interface {
    subnet_id          = local.subnet_id
    security_group_ids = [yandex_vpc_security_group.nginx.id]
    nat                = true
  }

  metadata = {
    user-data = templatefile("${path.module}/cloud-init.tftpl", {
      ssh_public_key = local.ssh_key
    })
  }
}

resource "yandex_lb_target_group" "web" {
  name = "netology-ha-targets"

  dynamic "target" {
    for_each = yandex_compute_instance.web
    content {
      subnet_id = local.subnet_id
      address   = target.value.network_interface[0].ip_address
    }
  }
}

resource "yandex_lb_network_load_balancer" "web" {
  name = "netology-ha-nlb"

  listener {
    name        = "http"
    port        = 80
    target_port = 80
    external_address_spec {
      ip_version = "ipv4"
    }
  }

  attached_target_group {
    target_group_id = yandex_lb_target_group.web.id

    healthcheck {
      name               = "http-check"
      interval           = 5
      timeout            = 2
      healthy_threshold  = 2
      unhealthy_threshold = 2
      http_options {
        port = 80
        path = "/"
      }
    }
  }
}

output "load_balancer_ip" {
  description = "Public IP address of the network load balancer"
  value       = one([for l in yandex_lb_network_load_balancer.web.listener : one(l.external_address_spec).address])
}

output "web_internal_ips" {
  description = "Internal addresses of two Nginx servers"
  value       = yandex_compute_instance.web[*].network_interface[0].ip_address
}
