mock_provider "hcloud" {
  mock_resource "hcloud_firewall" {
    defaults = {
      id = "1"
    }
  }
}

variables {
  servers = {
    foo = {
      server_type = "cx23"
      location    = "hel1"
      image       = "ubuntu-26.04"
    }
  }
  zones = {}
}

mock_provider "http" {
  mock_data "http" {
    defaults = {
      status_code   = 200
      response_body = "ssh-ed25519 AAAAone\nssh-ed25519 AAAAtwo\n"
    }
  }
}

run "server" {
  assert {
    condition     = hcloud_server.cloud["foo"].firewall_ids == toset([1])
    error_message = "Server must have the firewall attached."
  }

  assert {
    condition     = length(hcloud_ssh_key.github) == 3 && length(hcloud_server.cloud["foo"].ssh_keys) == 3
    error_message = "Server must have every GitHub key and the CI key."
  }

  assert {
    condition     = yamldecode(trimprefix(hcloud_server.cloud["foo"].user_data, "#cloud-config\n")).users[0].ssh_authorized_keys == ["ssh-ed25519 AAAAone", "ssh-ed25519 AAAAtwo", "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJRdVVMXYf2cIRJh06sDhs2Tvl7ODz4KQKIMYKhsgV/8 bruzit-infra-ci"]
    error_message = "User mb must have every GitHub key and the CI key."
  }

  assert {
    condition     = hcloud_server.cloud["foo"].labels == tomap({ role = "cloud", env = terraform.workspace })
    error_message = "Server must be labeled with role cloud and its workspace for the hcloud inventory groups."
  }
}

run "firewall" {
  command = plan

  assert {
    condition     = toset([for rule in hcloud_firewall.cloud["foo"].rule : "${rule.direction}/${rule.protocol}/${coalesce(rule.port, "-")}" if rule.direction == "in"]) == toset(["in/tcp/22", "in/icmp/-"])
    error_message = "Firewall must allow only 22/tcp and ICMP inbound."
  }

  assert {
    condition     = toset([for rule in hcloud_firewall.cloud["foo"].rule : "${rule.direction}/${rule.protocol}/${coalesce(rule.port, "-")}" if rule.direction == "out"]) == toset(["out/tcp/53", "out/tcp/80", "out/tcp/443", "out/tcp/853", "out/tcp/4460", "out/udp/53", "out/udp/123", "out/icmp/-"])
    error_message = "Firewall must allow only DNS, HTTP(S), NTP/NTS and ICMP outbound."
  }

  assert {
    condition     = alltrue([for rule in hcloud_firewall.cloud["foo"].rule : toset(rule.destination_ips) == toset(["0.0.0.0/0", "::/0"]) if rule.direction == "out"])
    error_message = "Outbound rules must allow any destination."
  }
}

run "hub" {
  command = plan

  variables {
    servers = {
      foo = {
        server_type   = "cx23"
        location      = "hel1"
        image         = "ubuntu-26.04"
        wireguard_hub = true
      }
    }
  }

  assert {
    condition     = toset([for rule in hcloud_firewall.cloud["foo"].rule : "${rule.direction}/${rule.protocol}/${coalesce(rule.port, "-")}" if rule.direction == "in"]) == toset(["in/tcp/22", "in/icmp/-", "in/udp/51820"])
    error_message = "Hub firewall must add only 51820/udp inbound."
  }

  assert {
    condition     = toset([for rule in hcloud_firewall.cloud["foo"].rule : "${rule.direction}/${rule.protocol}/${coalesce(rule.port, "-")}" if rule.direction == "out"]) == toset(["out/tcp/53", "out/tcp/80", "out/tcp/443", "out/tcp/853", "out/tcp/4460", "out/udp/53", "out/udp/123", "out/icmp/-"])
    error_message = "Hub firewall must add no outbound rule."
  }

  assert {
    condition     = hcloud_server.cloud["foo"].labels["wireguard"] == "hub"
    error_message = "Hub must be labeled wireguard=hub for the hcloud inventory group."
  }
}

run "no_keys" {
  command = plan

  override_data {
    target = data.http.github_keys
    values = {
      status_code   = 200
      response_body = "\n"
    }
  }

  expect_failures = [data.http.github_keys]
}

run "prod" {
  command = plan

  variables {
    servers = {}
    zones = {
      "example.com" = {
        "@ MX"       = ["0 ."]
        "@ TXT"      = ["\"v=spf1 -all\""]
        "_dmarc TXT" = ["\"v=DMARC1; p=reject\""]
      }
    }
  }

  override_resource {
    target = hcloud_zone.zone
  }

  override_resource {
    target = hcloud_zone_rrset.rrset
  }

  assert {
    condition     = length(hcloud_server.cloud) == 0 && length(hcloud_firewall.cloud) == 0 && length(hcloud_ssh_key.github) == 0
    error_message = "prod has no servers, so no firewalls or SSH keys."
  }

  assert {
    condition     = hcloud_zone.zone["example.com"].mode == "primary" && hcloud_zone.zone["example.com"].delete_protection
    error_message = "Zones are primary and delete-protected."
  }

  assert {
    condition     = [for r in hcloud_zone_rrset.rrset["example.com @ MX"].records : r.value] == ["0 ."] && hcloud_zone_rrset.rrset["example.com _dmarc TXT"].name == "_dmarc"
    error_message = "Record sets are keyed by \"<name> <type>\" with their values."
  }
}
