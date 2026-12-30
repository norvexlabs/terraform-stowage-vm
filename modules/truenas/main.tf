# One box on TrueNAS SCALE (25.04 or later). Its address is given (static, out of every DHCP pool):
# a restore keeps it. Once made (make): the core's seed, written as a disk file and a NoCloud seed;
# the zvol the disk is written into, a staging dataset for the uploads, the VM, its devices and its
# power, by truenas/truenas; and the core's install.
#
# What truenas/truenas cannot declare goes through the stowage provider: a file put on the host and
# a disk image written into a zvol by the creating release's installer's steps, `<short>-stow vm
# truenas import-image|seed` (the seed's ctl_path), run by local-exec at the create (the seed's
# through seed-upload.sh); a VM stopped before its devices are deleted by stowage_truenas_vm_stop.
# They read TRUENAS_ENDPOINT and TRUENAS_API_KEY from the environment, as truenas/truenas does: no
# credential enters a command line or the state.

locals {
  # TrueNAS names a VM with letters and digits alone: the VM, its zvol and its staging dataset all
  # take the name without its dashes, so two names that differ by dashes collide at the first
  # resource, and no name's zvol is another's staging dataset (`-staging` holds a dash).
  vm_name  = replace(var.name, "-", "")
  hostname = coalesce(var.hostname, lower(var.name))
  host     = split("/", var.address)[0]
  base     = "${var.pool}/${var.parent_dataset}/${lower(local.vm_name)}"

  # The NICs, the primary first, each by its role: the release's, or `primary` for a release that
  # declares none. A MAC not given is derived from the address and the role: locally administered,
  # the same on every plan and every operator's machine, and kept by a restore.
  primary = var.primary_role == null ? "primary" : var.primary_role
  roles   = concat([local.primary], sort(keys(var.extra_nics)))
  macs = {
    for r in local.roles : r => lower(lookup(var.macs, r, join(":", concat(["02"], regexall("..", substr(sha256("${var.address}/${r}"), 0, 10))))))
  }
  attach = merge({ (local.primary) = var.attach }, { for r, n in var.extra_nics : r => n.attach })

  # The seed names each NIC of a release that declares roles by its MAC (the primary takes the
  # seed's network; a secondary its own static address, or none). A release without roles is
  # given none: its one NIC keeps the kernel's name.
  interfaces = var.primary_role == null ? null : merge(
    { (var.primary_role) = "mac=${local.macs[var.primary_role]}" },
    { for r, n in var.extra_nics : r => join(",", compact([n.address == null ? "" : "static,address=${n.address}", "mac=${local.macs[r]}"])) },
  )

  step_env = { TRUENAS_INSECURE_SKIP_VERIFY = var.insecure ? "1" : "0" }
}

# ---------------------------------------------------------------- made: the core

locals {
  # What a power change changes (box.server), and what a restore replaces here: everything made for
  # the VM but the staging dataset (it holds uploads alone). The core adds its seed, install and
  # disk directory. A new seed is a new seed ISO, and a fresh zvol a new VM: each is listed, so a
  # restore's plan destroys nothing outside box.remake.
  server_address = "${var.self_address}.truenas_vm_power.vm[0]"
  remake_truenas = concat(
    [
      local.server_address,
      "${var.self_address}.terraform_data.first_boot[0]",
      "${var.self_address}.truenas_zvol.disk[0]",
      "${var.self_address}.terraform_data.image[0]",
      "${var.self_address}.terraform_data.seed[0]",
      "${var.self_address}.truenas_vm.vm[0]",
      "${var.self_address}.truenas_vm_device.disk[0]",
      "${var.self_address}.truenas_vm_device.seed[0]",
      "${var.self_address}.stowage_truenas_vm_stop.vm[0]",
    ],
    [for r in local.roles : "${var.self_address}.truenas_vm_device.nic[\"${r}\"]"],
  )
}

module "core" {
  source = "../.."
  count  = var.make ? 1 : 0

  self_address   = "${var.self_address}.module.core[0]"
  platform       = "truenas"
  address        = local.host
  server_id      = truenas_vm_power.vm[0].id
  server_address = local.server_address
  power          = local.running ? "on" : "off"
  remake_extra   = concat(local.remake_truenas, var.remake_extra)
  gate           = var.gate
  disk_dir       = var.disk_dir
  network        = { address = var.address, gateway = var.gateway, dns = var.dns }
  interfaces     = local.interfaces
  timezone       = var.timezone

  installer                    = var.installer
  release_version              = var.release_version
  hostname                     = local.hostname
  user                         = var.user
  ssh_key_file                 = var.ssh_key_file
  ssh_sources                  = var.ssh_sources
  ipv6                         = var.ipv6
  stack_ipv6                   = var.stack_ipv6
  add_hosts                    = var.add_hosts
  tls                          = var.tls
  domains                      = var.domains
  inputs                       = var.inputs
  deletion_protection          = var.deletion_protection
  allow_rollback               = var.allow_rollback
  allow_metered                = var.allow_metered
  plan_dry_run                 = var.plan_dry_run
  secret_inputs                = var.secret_inputs
  secret_inputs_version        = var.secret_inputs_version
  secret_rotations             = var.secret_rotations
  await_secrets                = var.await_secrets
  secrets                      = var.secrets
  secrets_export               = var.secrets_export
  restore_pending              = var.restore_pending
  given                        = var.given
  kit                          = var.kit
  kit_code                     = var.kit_code
  kit_version                  = var.kit_version
  backup                       = var.backup
  backup_rclone_config         = var.backup_rclone_config
  backup_rclone_config_version = var.backup_rclone_config_version
  restore_object               = var.restore_object
  restore_unrecorded           = var.restore_unrecorded
  restore_identity             = var.restore_identity
}

locals {
  seed     = var.make ? module.core[0].seed : null
  ctl_path = var.make ? module.core[0].seed.ctl_path : null
  # The size: given, else the release's recommended; the disk never under the release's own
  # (os_gib plus the app's space, never under image_gib).
  cpus       = var.make ? coalesce(var.cpus, try(local.seed.size.cpus.recommended, null), 2) : 0
  memory_mib = var.make ? coalesce(var.memory_mib, try(local.seed.size.memory_mib.recommended, null), 4096) : 0
  disk_gib   = var.make ? coalesce(var.disk_gib, local.seed.disk_file.disk_gib) : 0
  least_disk = var.make ? max(try(local.seed.disk["truenas"].os_gib + local.seed.size.app_gib.min, 0), coalesce(try(local.seed.disk_file.image_gib, null), 0)) : 0

  # Each NIC's LAN (the release's `kind: bridge` role it is a port of, from the seed), null for a NIC
  # of none and from a seed that names none. On the network of a NIC outside its LAN, a port would
  # have the VM lease its addresses there. One TrueNAS interface name is one network; two names
  # joined outside this module are not told.
  lans = var.make ? { for r in local.roles : r => try(local.seed.nics[r].bridge, null) } : {}
  port_clashes = flatten([for p, lan in local.lans : [
    for o, other in local.lans : "${p} (a port of the LAN ${lan}) and ${o}" if local.attach[o] == local.attach[p] && other != lan
  ] if lan != null])
  port_clash_message = "A port of the VM's LAN is on another NIC's network, where the VM would lease its addresses: ${join("; ", local.port_clashes)}. Give the port an `attach` of its own (extra_nics), a bridge no other NIC outside its LAN is on. In a restore, which keeps the NICs' record, give that apply -replace='${var.self_address}.terraform_data.nics_made[0]' too."
}

check "size" {
  assert {
    condition     = !var.make || try(local.cpus >= local.seed.size.cpus.recommended && local.memory_mib >= local.seed.size.memory_mib.recommended && local.disk_gib >= local.seed.disk["truenas"].os_gib + local.seed.size.app_gib.recommended, true)
    error_message = "The VM is under the release's recommended size (stowage_vm_seed's size.recommended)."
  }
}

# ---------------------------------------------------------------- made: create-time signal

# The VM's first boot: made with it, and by a restore (in remake). Its output equals
# plantimestamp() in the plan (and apply) that makes it alone: the VM is started then, whatever
# power says, so the install can run. Made after everything the VM boots from (stowage_truenas_vm_stop,
# made after the image, the seed, the VM and its devices) and before its power: an apply refused or
# failed before the VM is made leaves no record, and its retry is a first boot still.
resource "terraform_data" "first_boot" {
  count = var.make ? 1 : 0
  input = plantimestamp()
  lifecycle {
    ignore_changes = [input]
  }
  depends_on = [stowage_truenas_vm_stop.vm]
}

locals {
  booting = var.make ? terraform_data.first_boot[0].output == plantimestamp() : false
  # The server runs when power is on, and for its first boot whatever power says (the install
  # runs then): the server is given it, and so is the install, which records it (core `power`).
  running = var.power == "on" || local.booting
}

# ---------------------------------------------------------------- made: storage

# Holds the uploads (the disk on its way into the zvol, the seed ISO): TrueNAS's API deletes no
# file, so they live as long as this dataset.
resource "truenas_dataset" "staging" {
  count         = var.make ? 1 : 0
  name          = "${local.base}-staging"
  force_destroy = var.force_destroy

  lifecycle {
    precondition {
      condition     = var.gate == null || var.gate != ""
      error_message = "gate: the root's gate's id, or null."
    }
  }
}

# Grown in place with disk_gib. A smaller disk_gib fails at apply (TrueNAS refuses to shrink a zvol)
# before anything else changes: the VM, its devices, the power and the install all wait for it.
resource "truenas_zvol" "disk" {
  count         = var.make ? 1 : 0
  name          = local.base
  volsize       = local.disk_gib * 1073741824
  volblocksize  = 16384
  compression   = "lz4"
  force_destroy = var.force_destroy

  lifecycle {
    # The seed is made once (ignore_changes): its hostname and NICs are the VM's from its creation.
    precondition {
      condition     = local.seed.hostname == local.hostname
      error_message = "The VM is ${local.seed.hostname} from its creation (its seed): give that hostname back, or remove the box and make it again."
    }
    precondition {
      condition     = local.seed.network.address == var.address && local.seed.network.gateway == var.gateway && jsonencode(local.seed.network.dns) == jsonencode(var.dns)
      error_message = "address, gateway and dns are the VM's from its creation (its seed configures them): give them back (${local.seed.network.address}, ${local.seed.network.gateway}), or remove the box and make it again."
    }
    precondition {
      condition     = jsonencode(local.seed.interfaces) == jsonencode(local.interfaces)
      error_message = "primary_role, extra_nics and macs are the VM's from its creation (its seed names its NICs): give them back, or remove the box and make it again."
    }
    # Nothing is written or made for the VM either.
    precondition {
      condition     = length(local.port_clashes) == 0
      error_message = local.port_clash_message
    }
    precondition {
      condition     = local.cpus >= try(local.seed.size.cpus.min, 1) && local.memory_mib >= try(local.seed.size.memory_mib.min, 1024) && local.disk_gib >= local.least_disk
      error_message = "The VM is under the release's least size (cpus and memory_mib its min; the disk ${local.least_disk} GiB: its os_gib plus the app's min, never under its image): give more."
    }
  }
}

# The NICs' bridges and MACs the VM was made with: a NIC changed on a made VM would be changed
# while it runs, and a MAC the seed names it by would no longer be its own. Recorded once
# (ignore_changes) and compared at every plan.
resource "terraform_data" "nics_made" {
  count = var.make ? 1 : 0
  input = { attach = local.attach, macs = local.macs }

  lifecycle {
    ignore_changes = [input]
    # Here first: a refused attach is not recorded, so the next apply may give another.
    precondition {
      condition     = length(local.port_clashes) == 0
      error_message = local.port_clash_message
    }
    postcondition {
      condition     = jsonencode(self.input) == jsonencode({ attach = local.attach, macs = local.macs })
      error_message = "The NICs' bridges and MACs are the VM's from its creation (${jsonencode(self.input)}): give them back, or remove the box and make it again."
    }
  }
}

# The disk's contents, written once into the new zvol: import-image marks the zvol with the image it
# holds (a re-run with the same image changes nothing) and refuses one a VM device uses. The VM
# upgrades itself on its own disk, so a later release changes nothing here.
resource "terraform_data" "image" {
  count            = var.make ? 1 : 0
  triggers_replace = [truenas_zvol.disk[0].id, local.seed.disk_file.sha256]

  lifecycle {
    precondition {
      condition     = local.ctl_path != null && local.ctl_path != ""
      error_message = "The seed names no installer for this machine (ctl_path is null: the provider found no user cache directory to keep it in). Set XDG_CACHE_HOME or HOME, then plan again."
    }
  }

  provisioner "local-exec" {
    command = "exec \"$CTL\" vm truenas import-image"
    environment = merge(local.step_env, {
      CTL          = local.ctl_path
      IMAGE        = local.seed.disk_file.path
      IMAGE_SHA256 = local.seed.disk_file.sha256
      STAGING_DIR  = truenas_dataset.staging[0].mountpoint
      ZVOL         = truenas_zvol.disk[0].id
    })
  }
}

# The seed's NoCloud ISO on the host, named by the seed (its one-time host key's fingerprint): a new
# seed is a new file. seed-upload.sh builds it from the seed's user-data and meta-data in a private
# temporary directory, opens it and removes the directory, then becomes the installer (exec), which
# uploads it from that open descriptor: the key is on disk only while the ISO is built.
resource "terraform_data" "seed" {
  count            = var.make ? 1 : 0
  triggers_replace = [truenas_dataset.staging[0].id, local.seed.id]
  input            = "${truenas_dataset.staging[0].mountpoint}/seed-${substr(sha256(local.seed.id), 0, 16)}.iso"

  lifecycle {
    # Each reaches the script as one environment variable, which Linux caps at 128 KiB: each stays
    # under 120000 bytes (counted exactly: 3 bytes per 4 base64 characters, less the padding).
    precondition {
      condition     = alltrue([for v in [module.core[0].user_data, local.seed.meta_data] : length(base64encode(v)) / 4 * 3 - length(regexall("=", base64encode(v))) < 120000])
      error_message = "The seed's user-data or meta-data is 120000 bytes or more: an environment variable holds 128 KiB at most on Linux, and the seed step passes each in one."
    }
  }

  provisioner "local-exec" {
    command = "exec /bin/sh \"$UPLOAD\""
    environment = merge(local.step_env, {
      UPLOAD    = "${path.module}/seed-upload.sh"
      CTL       = local.ctl_path
      USER_DATA = module.core[0].user_data
      META_DATA = local.seed.meta_data
      SEED_PATH = self.input
    })
  }
}

# ---------------------------------------------------------------- made: the VM

# Started with the host (autostart). Constant, so a power change leaves it as it is (it changes
# truenas_vm_power and the install's power): a VM powered off starts again when the host reboots,
# and the next apply stops it.
resource "truenas_vm" "vm" {
  count            = var.make ? 1 : 0
  name             = local.vm_name
  description      = var.description
  vcpus            = 1
  cores            = local.cpus
  threads          = 1
  memory           = local.memory_mib
  bootloader       = "UEFI"
  cpu_mode         = "HOST-PASSTHROUGH"
  time             = "UTC"
  autostart        = true
  shutdown_timeout = 90

  # After the zvol: a change TrueNAS refuses there (a smaller disk) stops the apply before the VM
  # and its devices change.
  depends_on = [truenas_zvol.disk]
}

# Attached once the image is written (import-image refuses a zvol a VM device uses).
resource "truenas_vm_device" "disk" {
  count = var.make ? 1 : 0
  vm    = truenas_vm.vm[0].id
  order = 1001
  attributes = jsonencode({
    dtype  = "DISK"
    path   = "/dev/zvol/${truenas_zvol.disk[0].id}"
    type   = "VIRTIO"
    iotype = "THREADS"
  })
  depends_on = [terraform_data.image]
}

resource "truenas_vm_device" "nic" {
  for_each   = var.make ? toset(local.roles) : toset([])
  depends_on = [terraform_data.nics_made]
  vm         = truenas_vm.vm[0].id
  order      = 1002 + index(local.roles, each.key)
  attributes = jsonencode({
    dtype      = "NIC"
    type       = "VIRTIO"
    nic_attach = local.attach[each.key]
    mac        = local.macs[each.key]
  })
}

resource "truenas_vm_device" "seed" {
  count = var.make ? 1 : 0
  vm    = truenas_vm.vm[0].id
  order = 9999
  attributes = jsonencode({
    dtype = "CDROM"
    path  = terraform_data.seed[0].output
  })
}

# Stops the VM when destroyed, before the devices, which it depends on: TrueNAS refuses to delete a
# running VM's device, and truenas_vm_power's delete leaves the VM running. The stowage provider
# does it through TrueNAS's API, reading the TRUENAS_* variables as truenas/truenas does
# (TRUENAS_INSECURE_SKIP_VERIFY from the environment, not from insecure): no installer, whatever
# release made the VM.
resource "stowage_truenas_vm_stop" "vm" {
  count      = var.make ? 1 : 0
  vm_id      = truenas_vm.vm[0].id
  depends_on = [truenas_vm_device.disk, truenas_vm_device.nic, truenas_vm_device.seed]
}

# The VM's power: on, or off with its disk kept; on at its first boot (a create, a restore)
# whatever power says, so the install runs. Restarted when what the VM reads at boot changes: the
# disk written again, the size, a NIC, the seed. Never imported: an import records no
# restart_triggers, so its first apply would restart the VM.
resource "truenas_vm_power" "vm" {
  count   = var.make ? 1 : 0
  vm_id   = truenas_vm.vm[0].id
  running = local.running
  restart_triggers = {
    image = terraform_data.image[0].id
    shape = jsonencode([truenas_vm.vm[0].cores, truenas_vm.vm[0].memory])
    disk  = truenas_vm_device.disk[0].attributes
    nics  = jsonencode([for r in local.roles : truenas_vm_device.nic[r].attributes])
    seed  = truenas_vm_device.seed[0].attributes
  }
  depends_on = [stowage_truenas_vm_stop.vm]
}
