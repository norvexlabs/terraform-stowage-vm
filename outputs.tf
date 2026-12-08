output "box" {
  description = "The box in the root contract's shape (rule 4): a root outputs `boxes = { <name> = module.<name>.box }`."
  value = {
    made          = true
    address       = var.address
    user          = var.user
    host_key_line = local.install.host_key_line
    short_name    = local.seed.short_name
    version       = local.install.version
    names         = sort(distinct(values(var.domains)))
    ctl_path      = local.seed.ctl_path
    server        = var.server_address
    remake        = distinct(concat(var.remake_extra, local.own))
  }
}

output "seed" {
  description = "What a cloud module makes the server from (all but the cloud-config, which is `user_data`)."
  value = {
    id           = local.seed.id
    name         = local.seed.name
    installer    = local.seed.installer
    hostname     = local.seed.hostname
    short_name   = local.seed.short_name
    version      = local.seed.version
    disk         = local.seed.disk
    disk_file    = local.seed.disk_file
    app_gib      = local.seed.app_gib
    size         = local.seed.size
    firewall     = local.seed.firewall
    meta_data    = local.seed.meta_data
    ctl_path     = local.seed.ctl_path
    interfaces   = local.seed.interfaces
    network      = { address = local.seed.address, gateway = local.seed.gateway, dns = local.seed.dns }
    nics         = local.seed.nics
    capabilities = local.seed.capabilities
  }
}

output "user_data" {
  description = "The seed's cloud-config for the platform (it holds the one-time host key's private half)."
  value       = local.seed.user_data
  sensitive   = true
}

output "install_id" {
  description = "The install's id: a new one is a new install."
  value       = local.install.id
}

output "install_power" {
  description = "The power the install records (`power`): what the cloud module gave it."
  value       = local.install.power
}
