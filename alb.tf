resource "yandex_alb_target_group" "pool" {
  name = "hw4-targets"
  dynamic "target" {
    for_each = toset(["web1", "web2"])
    content {
      subnet_id  = yandex_vpc_subnet.sub[target.value].id
      ip_address = yandex_compute_instance.vm[target.value].network_interface[0].ip_address
    }
  }
}
resource "yandex_alb_backend_group" "group" {
  name = "hw4-backends"
  http_backend {
    name             = "hw4-http"
    port             = 8080
    weight           = 1
    target_group_ids = [yandex_alb_target_group.pool.id]
    healthcheck {
      timeout             = "2s"
      interval            = "5s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      http_healthcheck { path = "/" }
    }
  }
}
resource "yandex_alb_http_router" "router" { name = "hw4-router" }
resource "yandex_alb_virtual_host" "host" {
  name           = "hw4-host"
  http_router_id = yandex_alb_http_router.router.id
  route {
    name = "hw4-route"
    http_route {
      http_route_action { backend_group_id = yandex_alb_backend_group.group.id }
    }
  }
}
resource "yandex_alb_load_balancer" "lb" {
  name               = "hw4-alb"
  network_id         = yandex_vpc_network.net.id
  security_group_ids = [yandex_vpc_security_group.lb.id]
  allocation_policy {
    location {
      zone_id   = yandex_vpc_subnet.sub["web1"].zone
      subnet_id = yandex_vpc_subnet.sub["web1"].id
    }
  }
  listener {
    name = "hw4-listener"
    endpoint {
      address {
        external_ipv4_address {}
      }
      ports = [80]
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.router.id
      }
    }
  }
  depends_on = [yandex_alb_virtual_host.host]
}
output "alb" { value = yandex_alb_load_balancer.lb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address }
