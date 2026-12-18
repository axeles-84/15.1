resource "yandex_vpc_route_table" "nat_instance_route" {
  name       = "nat-instance-route"
  network_id = yandex_vpc_network.main.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    next_hop_address   = "192.168.10.254"
  }
}