output "box" {
  description = "The box in the root contract's shape (rule 4). Reserved (make = false): made false, its address, user and names, and nothing to power or remake."
  value = var.make ? module.core[0].box : {
    made          = false
    address       = scaleway_instance_ip.v4.address
    user          = var.user
    host_key_line = null
    short_name    = null
    version       = null
    names         = sort(distinct(values(var.domains)))
    ctl_path      = null
    server        = null
    remake        = tolist([])
  }
}

output "project" {
  description = "The release's project name (the seed's `name`, `describe`'s); null while reserved."
  value       = var.make ? module.core[0].seed.name : null
}

output "address" {
  description = "The reserved public IPv4 address (a DNS A record's)."
  value       = scaleway_instance_ip.v4.address
}

output "address6" {
  description = "The reserved routed IPv6 prefix (null without ipv6). The VM takes its address in it by SLAAC."
  value       = var.ipv6 ? scaleway_instance_ip.v6[0].prefix : null
}

output "server_id" {
  value = var.make ? scaleway_instance_server.vm[0].id : null
}

output "seed_id" {
  description = "The seed's id: a new one is a new first boot."
  value       = var.make ? module.core[0].seed.id : null
}

output "install_id" {
  value = var.make ? module.core[0].install_id : null
}

output "install_power" {
  value = var.make ? module.core[0].install_power : null
}

output "image_id" {
  description = "The image the server was made from: image_id, the published one, or the one registered here."
  value       = var.make ? scaleway_instance_server.vm[0].image : null
}

output "image_registered" {
  description = "Whether this module registered the release's disk as the image."
  value       = local.register
}

output "firewall" {
  description = "What Scaleway's firewall admits: SSH's sources, and each open port's."
  value = {
    ssh   = var.ssh_sources
    ports = local.open_ports
  }
}
