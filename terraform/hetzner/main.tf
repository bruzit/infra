data "http" "github_keys" {
  url = "https://github.com/bruzina.keys"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && length(compact(split("\n", self.response_body))) > 0
      error_message = "No SSH keys fetched from GitHub."
    }
  }
}

locals {
  ssh_keys = concat(
    [for key in split("\n", data.http.github_keys.response_body) : trimspace(key) if trimspace(key) != ""],
    ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJRdVVMXYf2cIRJh06sDhs2Tvl7ODz4KQKIMYKhsgV/8 bruzit-infra-ci"],
  )
  anywhere = ["0.0.0.0/0", "::/0"]
  outbound = { tcp = ["53", "80", "443", "853", "4460"], udp = ["53", "123"] }
}

resource "hcloud_ssh_key" "github" {
  for_each = length(var.servers) > 0 ? toset(local.ssh_keys) : toset([])

  name       = "github-${substr(sha256(each.key), 0, 8)}"
  public_key = each.key
}

resource "hcloud_firewall" "cloud" {
  for_each = var.servers

  name = each.key

  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "22"
    source_ips = local.anywhere
  }

  rule {
    direction  = "in"
    protocol   = "icmp"
    source_ips = local.anywhere
  }

  dynamic "rule" {
    for_each = each.value.wireguard_hub ? [51820] : []

    content {
      direction  = "in"
      protocol   = "udp"
      port       = rule.value
      source_ips = local.anywhere
    }
  }

  dynamic "rule" {
    for_each = flatten([for protocol, ports in local.outbound : [for port in ports : { protocol = protocol, port = port }]])

    content {
      direction       = "out"
      protocol        = rule.value.protocol
      port            = rule.value.port
      destination_ips = local.anywhere
    }
  }

  rule {
    direction       = "out"
    protocol        = "icmp"
    destination_ips = local.anywhere
  }
}

resource "hcloud_server" "cloud" {
  for_each = var.servers

  name         = each.key
  server_type  = each.value.server_type
  location     = each.value.location
  image        = each.value.image
  ssh_keys     = [for key in hcloud_ssh_key.github : key.id]
  firewall_ids = [hcloud_firewall.cloud[each.key].id]
  labels       = merge({ role = "cloud", env = terraform.workspace }, each.value.wireguard_hub ? { wireguard = "hub" } : {})

  user_data = "#cloud-config\n${yamlencode({
    disable_root   = true
    ssh_pwauth     = false
    package_update = true
    # The Hetzner datasource refreshes on boot via the first-boot NIC name (enp1s0), gone after set-name eth0
    updates = { network = { when = ["boot-new-instance"] } }
    users = [{
      name                = "mb"
      sudo                = "ALL=(ALL) NOPASSWD:ALL"
      ssh_authorized_keys = local.ssh_keys
    }]
  })}"
}

moved {
  from = hcloud_firewall.cloud0
  to   = hcloud_firewall.cloud["cloud0"]
}

moved {
  from = hcloud_server.cloud0
  to   = hcloud_server.cloud["cloud0"]
}
