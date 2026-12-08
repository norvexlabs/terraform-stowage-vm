# One box on VMware vSphere, through vCenter (an OVA deployment needs it). Its address is given
# (static, out of every DHCP pool): a restore keeps it. Once made (make): the core's seed, its disk
# written as the release's OVA and its NoCloud seed built as an ISO on this machine; the ISO
# uploaded to the datastore, the VM deployed from the OVA with its disk grown, its NICs by role and
# the ISO on its CD-ROM, by vmware/vsphere; the VM's power; and the core's install.
#
# vmware/vsphere cannot power a VM off (power_state is read-only) and its update of a VM powers it
# on: the power is stowage_vm_power's, which runs a release's installer on this machine
# (`<short>-stow vm vsphere power`: power_ctl_path, else the seed's ctl_path). A change of the VM
# while it is off boots it (vmware/vsphere's update), and the same apply powers it off again: the
# power is made again after any update of the VM (replace_triggered_by).

locals {
  hostname = coalesce(var.hostname, lower(var.name))
  host     = split("/", var.address)[0]

  # The NICs, the primary first, each by its role: the release's, or `primary` for a release that
  # declares none. A MAC not given is derived from the address and the role, in vSphere's range for
  # static MACs (00:50:56:00:00:00 to 00:50:56:3f:ff:ff, which vCenter accepts on every version):
  # the same on every plan and every operator's machine, and kept by a restore.
  primary = var.primary_role == null ? "primary" : var.primary_role
  roles   = concat([local.primary], sort(keys(var.extra_nics)))
  mac_sum = { for r in local.roles : r => sha256("${var.address}/${r}") }
  macs = {
    for r in local.roles : r => lower(lookup(var.macs, r, format("00:50:56:%02x:%s:%s", parseint(substr(local.mac_sum[r], 0, 2), 16) % 64, substr(local.mac_sum[r], 2, 2), substr(local.mac_sum[r], 4, 2))))
  }
  networks = merge({ (local.primary) = var.network }, { for r, n in var.extra_nics : r => n.network })

  # The seed names each NIC of a release that declares roles by its MAC (the primary takes the
  # seed's network; a secondary its own static address, or none). A release without roles is
  # given none: its one NIC keeps the kernel's name.
  interfaces = var.primary_role == null ? null : merge(
    { (var.primary_role) = "mac=${local.macs[var.primary_role]}" },
    { for r, n in var.extra_nics : r => join(",", compact([n.address == null ? "" : "static,address=${n.address}", "mac=${local.macs[r]}"])) },
  )

  # What the release's OVA declares (Stowage's OVF descriptor), which the VM keeps: its guest type,
  # the SATA controller its disk is on, and the network name its NIC maps from. The provider's
  # defaults (otherGuest64, a SCSI disk) would change the one and leave the OVA's disk unmanaged
  # beside a blank one.
  ova_guest_id         = "other4xLinux64Guest"
  ova_sata_controllers = 1
  ova_network          = "VM Network"
}

# ---------------------------------------------------------------- made: what vCenter holds

data "vsphere_datacenter" "dc" {
  count = var.make ? 1 : 0
  name  = var.datacenter
}

data "vsphere_compute_cluster" "cluster" {
  count         = var.make && var.cluster != null ? 1 : 0
  name          = var.cluster
  datacenter_id = data.vsphere_datacenter.dc[0].id
}

data "vsphere_host" "host" {
  count         = var.make ? 1 : 0
  name          = var.esxi_host
  datacenter_id = data.vsphere_datacenter.dc[0].id
}

data "vsphere_datastore" "ds" {
  count         = var.make ? 1 : 0
  name          = var.datastore
  datacenter_id = data.vsphere_datacenter.dc[0].id
}

# One per network a NIC attaches to (names known at plan).
data "vsphere_network" "nic" {
  for_each      = var.make ? toset(values(local.networks)) : toset([])
  name          = each.value
  datacenter_id = data.vsphere_datacenter.dc[0].id
}

# ---------------------------------------------------------------- made: the core

locals {
  # What a power change changes (box.server), and what a restore replaces here: the power, the
  # first-boot record, the VM, the seed ISO's build, its upload and the removal of its local copy.
  # The core adds its seed, install and disk directory. A new seed is a new ISO and a new VM: each is
  # listed, so a restore's plan destroys nothing outside box.remake.
  server_address = "${var.self_address}.stowage_vm_power.vm[0]"
  remake_vsphere = [
    local.server_address,
    "${var.self_address}.terraform_data.first_boot[0]",
    "${var.self_address}.vsphere_virtual_machine.vm[0]",
    "${var.self_address}.terraform_data.seed[0]",
    "${var.self_address}.vsphere_file.seed[0]",
    "${var.self_address}.terraform_data.seed_uploaded[0]",
  ]
}

module "core" {
  source = "../.."
  count  = var.make ? 1 : 0

  self_address   = "${var.self_address}.module.core[0]"
  platform       = "vmware"
  address        = local.host
  server_id      = stowage_vm_power.vm[0].id
  server_address = local.server_address
  power          = local.running ? "on" : "off"
  remake_extra   = concat(local.remake_vsphere, var.remake_extra)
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
  add_hosts                    = var.add_hosts
  tls                          = var.tls
  domains                      = var.domains
  inputs                       = var.inputs
  deletion_protection          = var.deletion_protection
  allow_rollback               = var.allow_rollback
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
  restore_identity             = var.restore_identity
}

locals {
  seed = var.make ? module.core[0].seed : null
  # The installer stowage_vm_power runs: power_ctl_path (`~` expanded), else the seed's (the first
  # release's: the seed is made once). "-" when neither names one (the seed's is null on a machine
  # without the provider's user cache directory): refused by stowage_vm_power's precondition before
  # the provider reads it, never a missing argument.
  ctl_path = var.make ? coalesce(var.power_ctl_path == null ? null : pathexpand(var.power_ctl_path), local.seed.ctl_path, "-") : null
  # The seed's installer has `vm vsphere power` when the Stowage that built its release offers it:
  # the seed's capabilities name it (a name tested, never a Stowage version compared).
  seed_powers = var.make ? contains(coalesce(local.seed.capabilities, []), "vsphere-power") : false
  # The size: given, else the release's recommended; the disk never under the release's own
  # (os_gib plus the app's space, never under the OVA's capacity, image_gib, which vSphere does
  # not shrink).
  cpus       = var.make ? coalesce(var.cpus, try(local.seed.size.cpus.recommended, null), 2) : 0
  memory_mib = var.make ? coalesce(var.memory_mib, try(local.seed.size.memory_mib.recommended, null), 4096) : 0
  disk_gib   = var.make ? coalesce(var.disk_gib, local.seed.disk_file.disk_gib) : 0
  least_disk = var.make ? max(try(local.seed.disk["vmware"].os_gib + local.seed.size.app_gib.min, 0), coalesce(try(local.seed.disk_file.image_gib, null), 0)) : 0

  # The seed ISO's file, named by the seed alone (its one-time host key's fingerprint): a new seed
  # is a new file, on this machine and on the datastore, and nothing else renames it.
  seed_iso = var.make ? "seed-${substr(sha256(local.seed.id), 0, 16)}.iso" : null
}

check "size" {
  assert {
    condition     = !var.make || try(local.cpus >= local.seed.size.cpus.recommended && local.memory_mib >= local.seed.size.memory_mib.recommended && local.disk_gib >= local.seed.disk["vmware"].os_gib + local.seed.size.app_gib.recommended, true)
    error_message = "The VM is under the release's recommended size (stowage_vm_seed's size.recommended)."
  }
}

# ---------------------------------------------------------------- made: create-time signal

# The VM's first boot: made with it, and by a restore (in remake). Its output equals
# plantimestamp() in the plan (and apply) that makes it alone: the VM runs then, whatever power
# says, so the install can run. Made after the VM: an apply refused before the VM is made (its
# preconditions) leaves no record, and its retry is a first boot still.
resource "terraform_data" "first_boot" {
  count = var.make ? 1 : 0
  input = plantimestamp()
  lifecycle {
    ignore_changes = [input]
  }
  depends_on = [vsphere_virtual_machine.vm]
}

locals {
  booting = var.make ? terraform_data.first_boot[0].output == plantimestamp() : false
  # The VM runs when power is on, and for its first boot whatever power says (the install runs
  # then): stowage_vm_power is given it, and so is the install, which records it (core `power`).
  running = var.power == "on" || local.booting
}

# ---------------------------------------------------------------- made: the seed ISO

# The seed's NoCloud ISO, built on this machine by seed-iso.sh (xorriso) from the seed's user-data
# and meta-data, 0600 in seed_dir (made 0700), for vsphere_file to upload: vsphere_file reads a
# local file, so the ISO, which holds the one-time host key's private half, is on this machine's
# disk from this step until terraform_data.seed_uploaded removes it, right after the upload. A
# destroy removes it too (an apply that failed before the upload leaves it).
# The path is the one the ISO was built at (ignore_changes): a later seed_dir changes neither the
# upload's source nor what the destroy removes. An upload that failed is retried from the machine
# that built the ISO; elsewhere the ISO is not there, and
# `apply -replace=<self_address>.terraform_data.seed[0]` builds and uploads it again.
resource "terraform_data" "seed" {
  count            = var.make ? 1 : 0
  triggers_replace = [local.seed.id]
  # As given (`~/…`): expanded where it is used.
  input = "${var.seed_dir}/${local.seed_iso}"

  lifecycle {
    ignore_changes = [input]
    # Each reaches the script as one environment variable, which Linux caps at 128 KiB: each stays
    # under 120000 bytes (counted exactly: 3 bytes per 4 base64 characters, less the padding).
    precondition {
      condition     = alltrue([for v in [module.core[0].user_data, local.seed.meta_data] : length(base64encode(v)) / 4 * 3 - length(regexall("=", base64encode(v))) < 120000])
      error_message = "The seed's user-data or meta-data is 120000 bytes or more: an environment variable holds 128 KiB at most on Linux, and the seed step passes each in one."
    }
  }

  provisioner "local-exec" {
    command = "exec /bin/sh \"$BUILD\""
    environment = {
      BUILD     = "${path.module}/seed-iso.sh"
      USER_DATA = module.core[0].user_data
      META_DATA = local.seed.meta_data
      ISO       = abspath(pathexpand(self.input))
    }
  }

  provisioner "local-exec" {
    when    = destroy
    command = "rm -f -- \"$ISO\""
    environment = {
      ISO = abspath(pathexpand(self.input))
    }
  }
}

# The ISO on the datastore, under stowage/ (made if missing, and kept: vsphere_file deletes no
# directory). Uploaded again only with a new build (a new seed), never with a new seed_dir.
# source_file is an absolute path on the machine that built the ISO (vsphere_file opens it as
# given, so `~` is expanded here): the exception to "no state holds this machine", as is the VM's
# ovf_deploy.local_ovf_path. Both are read at their create alone and ignored after it
# (ignore_changes), so another machine's plan shows no change.
resource "vsphere_file" "seed" {
  count              = var.make ? 1 : 0
  datacenter         = var.datacenter
  datastore          = var.datastore
  source_file        = abspath(pathexpand(terraform_data.seed[0].output))
  destination_file   = "stowage/${local.seed_iso}"
  create_directories = true

  lifecycle {
    ignore_changes       = [source_file]
    replace_triggered_by = [terraform_data.seed[0].id]
  }
}

# The local ISO removed once uploaded: again at each build (a rebuild of the same seed uploads to
# the same file, whose id does not change) and each upload.
resource "terraform_data" "seed_uploaded" {
  count            = var.make ? 1 : 0
  triggers_replace = [terraform_data.seed[0].id, vsphere_file.seed[0].id]
  input            = terraform_data.seed[0].output

  provisioner "local-exec" {
    command = "rm -f -- \"$ISO\""
    environment = {
      ISO = abspath(pathexpand(self.input))
    }
  }
}

# ---------------------------------------------------------------- made: the VM

# The NICs' networks and MACs the VM was made with: the seed names its NICs by MAC and is made
# once. Recorded once (ignore_changes) and compared at every plan.
resource "terraform_data" "nics_made" {
  count = var.make ? 1 : 0
  input = { networks = local.networks, macs = local.macs }

  lifecycle {
    ignore_changes = [input]
    postcondition {
      condition     = jsonencode(self.input) == jsonencode({ networks = local.networks, macs = local.macs })
      error_message = "The NICs' networks and MACs are the VM's from its creation (${jsonencode(self.input)}): give them back, or remove the box and make it again."
    }
  }
}

# Deployed from the release's OVA (read once: a later release is an upgrade of the VM, never a new
# one), powered on by its deployment. Its disk grows in place with disk_gib; vSphere refuses a
# smaller one.
resource "vsphere_virtual_machine" "vm" {
  count            = var.make ? 1 : 0
  name             = var.name
  datacenter_id    = data.vsphere_datacenter.dc[0].id
  annotation       = var.description
  folder           = var.folder
  resource_pool_id = var.cluster == null ? data.vsphere_host.host[0].resource_pool_id : data.vsphere_compute_cluster.cluster[0].resource_pool_id
  datastore_id     = data.vsphere_datastore.ds[0].id
  host_system_id   = data.vsphere_host.host[0].id
  num_cpus         = local.cpus
  memory           = local.memory_mib
  firmware         = "efi"
  guest_id         = local.ova_guest_id

  sata_controller_count = local.ova_sata_controllers

  # The address is given, and stowage_vm_install waits for the first boot over SSH: vSphere's
  # guest network waiters are off.
  wait_for_guest_net_timeout = 0
  wait_for_guest_ip_timeout  = 0

  # local_ovf_path: the absolute path the seed wrote the OVA at on this machine (the provider needs
  # one at the create), in state; ignored after the create (ignore_changes below).
  ovf_deploy {
    local_ovf_path    = local.seed.disk_file.path
    disk_provisioning = "thin"
    ovf_network_map = {
      (local.ova_network) = data.vsphere_network.nic[local.networks[local.primary]].id
    }
  }

  # The NICs, the primary first, each on its network with the MAC the seed names it by.
  dynamic "network_interface" {
    for_each = local.roles
    content {
      network_id     = data.vsphere_network.nic[local.networks[network_interface.value]].id
      use_static_mac = true
      mac_address    = local.macs[network_interface.value]
    }
  }

  # The OVA's disk, on its SATA controller, grown to disk_gib.
  disk {
    label           = "disk0"
    size            = local.disk_gib
    controller_type = "sata"
    unit_number     = 0
  }

  cdrom {
    datastore_id = data.vsphere_datastore.ds[0].id
    path         = vsphere_file.seed[0].destination_file
  }

  lifecycle {
    # The OVA is read once, at the deployment. The host and the datastore are where it is
    # deployed: DRS and Storage DRS move it after.
    ignore_changes = [ovf_deploy, host_system_id, datastore_id]

    # The seed is made once (ignore_changes): its hostname, addressing and NICs are the VM's from
    # its creation.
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
    # Derived and given alike (a given MAC may equal another role's derived one).
    precondition {
      condition     = length(distinct(values(local.macs))) == length(local.macs)
      error_message = "Two NICs take the same MAC (${jsonencode(local.macs)}): give macs for one of them, in 00:50:56:00:00:00 to 00:50:56:3f:ff:ff."
    }
    # Before the VM is made (and its first-boot record): stowage_vm_power, made after it, runs this
    # installer.
    precondition {
      condition     = local.ctl_path != "-"
      error_message = "The seed names no installer for this machine (its ctl_path is null: the provider found no user cache directory to keep it in), and power_ctl_path is null. Give power_ctl_path (the installer of a release with a kairos shape built by Stowage 0.61.0 or later), or set XDG_CACHE_HOME or HOME, then plan again."
    }
    precondition {
      condition     = var.power_ctl_path != null || local.seed_powers
      error_message = "The seed's release was built by a Stowage without `vm vsphere power` (its capabilities do not name vsphere-power: a Stowage before 0.61.0), which stowage_vm_power runs. Give power_ctl_path: on this machine, the installer of a release with a kairos shape built by Stowage 0.61.0 or later, e.g. that release's stowage_vm_seed ctl_path."
    }
    precondition {
      condition     = try(local.seed.disk_file.format, null) == "ova"
      error_message = "The seed's disk file is not an OVA (disk_file.format ${coalesce(try(local.seed.disk_file.format, null), "null")}): the release's vmware disk is one; check the seed's platform and disk_dir."
    }
    precondition {
      condition     = local.cpus >= try(local.seed.size.cpus.min, 1) && local.memory_mib >= try(local.seed.size.memory_mib.min, 1024) && local.disk_gib >= local.least_disk
      error_message = "The VM is under the release's least size (cpus and memory_mib its min; the disk ${local.least_disk} GiB: its os_gib plus the app's min, never under the OVA's capacity): give more."
    }
  }

  depends_on = [terraform_data.nics_made]
}

# The VM's power: on, or off (its guest shut down through VMware Tools, forced off after
# shutdown_timeout unless force_off is false); on at its first boot (a create, a restore) whatever
# power says, so the install runs. A power change updates it in place and the install's power,
# nothing else. Its destroy leaves the VM as it is (the VM's own destroy powers it off).
resource "stowage_vm_power" "vm" {
  count            = var.make ? 1 : 0
  ctl_path         = local.ctl_path
  platform         = "vmware"
  vm               = vsphere_virtual_machine.vm[0].moid
  vm_uuid          = vsphere_virtual_machine.vm[0].id
  power            = local.running ? "on" : "off"
  shutdown_timeout = var.shutdown_timeout
  force_off        = var.force_off
  timeouts {
    create = var.power_timeout
    update = var.power_timeout
  }

  lifecycle {
    # vmware/vsphere's update of the VM (any setting or device it writes) powers the VM on: any
    # planned update or replace of the VM makes the power again in the same apply, after the VM's
    # change. The delete runs nothing; the create sets the power asked. A power plan never changes
    # the VM, so it updates the power in place.
    replace_triggered_by = [vsphere_virtual_machine.vm[count.index]]
  }
}
