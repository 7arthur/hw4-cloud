variable "admin_ip" {
  type = string
  validation {
    condition     = can(cidrhost("${var.admin_ip}/32", 0)) && !strcontains(var.admin_ip, ":")
    error_message = "Укажите один IPv4 без маски."
  }
}
variable "public_key" { type = string }
locals {
  zones = { jump = "ru-central1-e", web1 = "ru-central1-a", web2 = "ru-central1-d" }
  hosts = { jump = "10.42.0.10", web1 = "10.42.1.11", web2 = "10.42.2.12" }
}
resource "yandex_vpc_network" "net" { name = "hw4-net" }
resource "yandex_vpc_subnet" "sub" {
  for_each       = local.hosts
  name           = "hw4-sub-${each.key}"
  zone           = local.zones[each.key]
  network_id     = yandex_vpc_network.net.id
  v4_cidr_blocks = [cidrsubnet("10.42.0.0/16", 8, tonumber(split(".", each.value)[2]))]
}
resource "yandex_vpc_security_group" "jump" {
  name       = "hw4-jump"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = ["${var.admin_ip}/32"]
  }
  dynamic "egress" {
    for_each = var.probe_alb == "" ? [] : [var.probe_alb]
    content {
      protocol       = "TCP"
      port           = 80
      v4_cidr_blocks = ["${egress.value}/32"]
    }
  }
  egress {
    protocol       = "TCP"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["10.42.0.0/22"]
  }
}
resource "yandex_vpc_security_group" "lb" {
  name       = "hw4-lb"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = concat(["${var.admin_ip}/32"], var.probe_ip == "" ? [] : ["${var.probe_ip}/32"])
  }
  ingress {
    protocol          = "TCP"
    port              = 30080
    predefined_target = "loadbalancer_healthchecks"
  }
  ingress {
    protocol          = "ANY"
    predefined_target = "self_security_group"
  }
  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "yandex_vpc_security_group" "web" {
  name       = "hw4-web"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol          = "TCP"
    port              = 8080
    security_group_id = yandex_vpc_security_group.lb.id
  }
  ingress {
    protocol          = "TCP"
    port              = 22
    security_group_id = yandex_vpc_security_group.jump.id
  }
}
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}
resource "yandex_compute_instance" "vm" {
  for_each    = local.hosts
  name        = "hw4-${each.key}"
  hostname    = "hw4-${each.key}"
  zone        = local.zones[each.key]
  platform_id = "standard-v3"
  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }
  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
    }
  }
  network_interface {
    subnet_id          = yandex_vpc_subnet.sub[each.key].id
    ip_address         = each.value
    nat                = each.key == "jump"
    security_group_ids = [each.key == "jump" ? yandex_vpc_security_group.jump.id : yandex_vpc_security_group.web.id]
  }
  metadata = {
    user-data = templatefile("cloud-init.yaml.tftpl", { key = trimspace(file(pathexpand(var.public_key))), web = each.key != "jump", host = "hw4-${each.key}", probe_key = var.probe_key, probe_alb = var.probe_alb, script = filebase64("probe.sh") })
  }
}
output "jump" { value = yandex_compute_instance.vm["jump"].network_interface[0].nat_ip_address }
output "addresses" {
  value = {
    for name, vm in yandex_compute_instance.vm : name => {
      private_ip = vm.network_interface[0].ip_address
      public_ip  = vm.network_interface[0].nat_ip_address
      nat        = vm.network_interface[0].nat
      subnet     = vm.network_interface[0].subnet_id
      groups     = vm.network_interface[0].security_group_ids
    }
  }
}
variable "probe_alb" {
  type    = string
  default = ""
}
variable "probe_ip" {
  type    = string
  default = ""
}
variable "probe_key" {
  type    = string
  default = ""
}
