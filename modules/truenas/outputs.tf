output "box" {
  description = "The box in the root contract's shape (rule 4). Reserved (make = false): made false, its address, user and names, and nothing to power or remake."
  value = var.make ? module.core[0].box : {
    made          = false
    address       = local.host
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
  description = "The VM's IPv4 address (without its prefix)."
  value       = local.host
}

output "macs" {
  description = "Each NIC's MAC by role, the primary's under primary_role (or `primary`)."
  value       = local.macs
}

output "vm_id" {
  description = "The VM's id on TrueNAS (truenas_vm's import id)."
  value       = var.make ? truenas_vm.vm[0].id : null
}

output "zvol" {
  value = var.make ? truenas_zvol.disk[0].id : null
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
