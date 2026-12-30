# The cloud-agnostic core of one box: its release's first-boot material (stowage_vm_seed), the
# install kept over SSH (stowage_vm_install), and the `box` output in the root contract's shape.
# A cloud module (modules/<cloud>) calls it, makes the server from `seed` and `user_data`, and
# gives back the server's id, address and the addresses a restore replaces.

# The directory the release's disk is written into, made before the seed writes it.
resource "terraform_data" "disk_dir" {
  count = var.disk_dir == null ? 0 : 1
  # As given (`~/…`): state holds nothing of this machine's, so another operator's plan shows no
  # change. Expanded where it is used. Another path is recorded in place: the seed's disk was
  # written at the first boot, and a remake (box.remake names this) makes the new path's directory.
  input = var.disk_dir
  provisioner "local-exec" {
    command     = "mkdir -p \"$DIR\""
    environment = { DIR = abspath(pathexpand(self.input)) }
  }
}

resource "stowage_vm_seed" "vm" {
  installer      = var.installer
  platform       = var.platform
  hostname       = var.hostname
  user           = var.user
  ssh_public_key = file(pathexpand("${var.ssh_key_file}.pub"))
  timezone       = var.timezone
  network        = var.network == null ? "dhcp" : "static"
  address        = try(var.network.address, null)
  gateway        = try(var.network.gateway, null)
  dns            = try(var.network.dns, null)
  interfaces     = var.interfaces
  ipv6           = var.ipv6
  stack_ipv6     = var.stack_ipv6
  ssh_allow      = var.ssh_sources
  add_hosts      = var.add_hosts
  tls            = var.tls
  domains        = var.domains
  inputs         = var.inputs
  # A restore's seed (made again by -replace) waits for the box's secrets export.
  await_secrets = var.await_secrets || var.restore_pending
  # Absolute (the provider runs the installer in a private directory); the seed ignores changes,
  # so the path of the machine that made it never diffs on another.
  disk_dir = var.disk_dir == null ? null : abspath(pathexpand(terraform_data.disk_dir[0].output))

  timeouts {
    create = "60m"
  }

  # The first boot's: a later installer or setting would make a new seed (a new one-time key, the
  # VM made again). The VM upgrades by the install's version.
  lifecycle {
    ignore_changes = all
    # Made after the root's gate (a dependency: its checks refuse a create first).
    precondition {
      condition     = var.gate == null || var.gate != ""
      error_message = "gate: the root's gate's id, or null."
    }
  }
}

locals {
  seed    = stowage_vm_seed.vm
  version = coalesce(var.release_version, local.seed.version)
  # A restore's install takes the export, never a kit. kit_wo_version counts at create alone
  # (ignore_changes below): the value a restore's create recorded never shows as a change after.
  kit_version = var.restore_pending ? null : var.kit_version

  # The provider logs in with ssh_key_file, which the VM authorizes only if its public key is the
  # one the seed gave the first boot: the seed ignores changes, so another key would plan the
  # install alone, which cannot log in. Compared by type and key, the comment and spacing aside;
  # a seed holding no key (the installer's default then) is not compared.
  ssh_key_pattern = "^\\s*(\\S+)\\s+(\\S+)"
  ssh_key_text    = trimprefix(file(pathexpand("${var.ssh_key_file}.pub")), "\uFEFF")
  ssh_key_given   = try(regex(local.ssh_key_pattern, local.ssh_key_text), [trimspace(local.ssh_key_text)])
  ssh_key_seeded  = local.seed.ssh_public_key == null ? [] : try(regex(local.ssh_key_pattern, trimprefix(local.seed.ssh_public_key, "\uFEFF")), [trimspace(local.seed.ssh_public_key)])
  ssh_key_holds   = length(local.ssh_key_seeded) == 0 || join(" ", local.ssh_key_given) == join(" ", local.ssh_key_seeded)
  # The grep only for a key read as type and base64 key: anything else could break its quoting.
  ssh_key_find         = length(local.ssh_key_seeded) == 2 && can(regex("^[A-Za-z0-9+/]+=*$", element(local.ssh_key_seeded, length(local.ssh_key_seeded) - 1))) ? " (grep -lF '${element(local.ssh_key_seeded, length(local.ssh_key_seeded) - 1)}' ~/.ssh/*.pub names its .pub if it is there)" : ""
  ssh_key_hold_message = "ssh_key_file: ${var.ssh_key_file}.pub is not the key this box's seed authorized at the VM's first boot (${join(" ", local.ssh_key_seeded)}), which the install logs in with. Give back the ssh_key_file the box was made with${local.ssh_key_find}. To change the key, or without its private key, first lower the box's protection with that path's .pub holding this public key (its private key may be gone): apply deletion_protection = false with -refresh=false. Then either make the box again with the new key by a restore (give the new ssh_key_file, and the same path to the stowage provider, which logs in with it: its private_key_file, or STOWAGE_PRIVATE_KEY_FILE; apply -replace each box.remake address with restore_pending = true and the box's secrets_export, with -refresh=false: a refresh would log in to the VM as it is with the new key), or retire it (destroy with -refresh=false)."
}

# The install: a kit (kit_wo), given material (given_wo) or neither at its first install; the
# provider refuses a kit beside given material.
resource "stowage_vm_install" "vm" {
  host = var.address
  user = var.user
  # No private_key_file: state would hold it, and a refresh reads state alone, so another operator's
  # would log in with a path of this machine. The root gives it to the provider.
  known_hosts_line = local.seed.known_hosts_line
  short_name       = local.seed.short_name
  version          = local.version
  platform         = var.platform
  ssh_allow        = toset(var.ssh_sources)
  power            = var.power

  inputs                   = var.inputs
  tls                      = var.tls
  domains                  = var.domains
  secret_inputs_wo         = var.secret_inputs
  secret_inputs_wo_version = var.secret_inputs_version
  secret_rotations         = var.secret_rotations
  secrets_wo               = var.secrets_export != null ? var.secrets_export : var.secrets
  given_wo                 = var.given
  kit_wo                   = var.kit
  kit_code_wo              = var.kit_code
  kit_wo_version           = local.kit_version

  backup                          = var.backup
  backup_rclone_config_wo         = var.backup_rclone_config
  backup_rclone_config_wo_version = var.backup_rclone_config_version
  restore                         = var.restore_object == null ? null : { object = var.restore_object, unrecorded = var.restore_unrecorded }
  restore_identity_wo             = var.restore_identity

  deletion_protection = var.deletion_protection
  allow_rollback      = var.allow_rollback
  allow_metered       = var.allow_metered
  plan_dry_run        = var.plan_dry_run

  timeouts {
    create = "45m"
    update = "45m"
  }

  lifecycle {
    ignore_changes = [kit_wo_version]
    # The server first: the install reaches it over SSH.
    precondition {
      condition     = var.server_id != ""
      error_message = "server_id: the cloud server's id."
    }
    # The export is the box itself (contract rule 8).
    precondition {
      condition     = var.secrets_export == null || (var.kit == null && var.kit_code == null && var.given == null)
      error_message = "secrets_export with a kit or given: a box made again from its export takes neither."
    }
    precondition {
      condition     = local.ssh_key_holds
      error_message = local.ssh_key_hold_message
    }
    # A seed is read once, when the box is made (ignore_changes above): IPv6 settings other than
    # its own would change nothing on the box.
    precondition {
      condition     = stowage_vm_seed.vm.ipv6 == var.ipv6 && stowage_vm_seed.vm.stack_ipv6 == var.stack_ipv6
      error_message = "ipv6 and stack_ipv6: this box was made with ipv6 = ${stowage_vm_seed.vm.ipv6}, stack_ipv6 = ${stowage_vm_seed.vm.stack_ipv6 == null ? "null" : tostring(stowage_vm_seed.vm.stack_ipv6)}, and its seed is read only when it is made: give those back, or make the box again with the new values by a restore (apply -replace each box.remake address with restore_pending = true and the box's secrets_export)."
    }
  }
}

locals {
  install = stowage_vm_install.vm

  # This instance's own addresses, as the root sees them (self_address).
  own = concat(
    ["${var.self_address}.stowage_vm_install.vm"],
    ["${var.self_address}.stowage_vm_seed.vm"],
    var.disk_dir == null ? [] : ["${var.self_address}.terraform_data.disk_dir[0]"],
  )
}
