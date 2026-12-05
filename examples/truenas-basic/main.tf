# One box, `app`, of one release on TrueNAS SCALE: the smallest root that meets the root contract
# with terraform-stowage-vm. A product's root composes its boxes the same way, one module call each.

module "app" {
  # Outside this repository, the signed package pinned by digest (a tag can move):
  # source = "oci://ghcr.io/norvexlabs/terraform-stowage-vm//modules/truenas?digest=sha256:<64 hex>"
  source = "../../modules/truenas"

  # The address this call has in the root: every address in its box starts with it.
  self_address = "module.app"
  make         = var.make
  power        = var.power

  name           = replace(var.slug, "/[^A-Za-z0-9]/", "")
  hostname       = var.slug
  pool           = var.pool
  parent_dataset = var.parent_dataset
  attach         = var.attach
  address        = var.addresses["app"]
  gateway        = var.gateway
  dns            = var.dns
  insecure       = var.insecure
  disk_dir       = var.disk_dir

  installer           = var.installers["app"]
  release_version     = var.release_version
  user                = var.user
  ssh_key_file        = var.ssh_key_file
  ssh_sources         = var.ssh_sources
  deletion_protection = var.deletion_protection

  tls                   = "internal"
  domains               = var.domains
  inputs                = var.inputs
  secret_inputs         = var.secret_inputs
  secret_inputs_version = var.secret_inputs_version
  secret_rotations      = var.secret_rotations
  backup                = var.backup
  secrets_export        = var.secrets_export == null ? null : lookup(var.secrets_export, "app", null)
  restore_pending       = var.restore_pending
}
