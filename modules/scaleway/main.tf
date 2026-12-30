# One box on Scaleway: its reserved addresses (a routed IPv4, and a routed IPv6 prefix), made
# first and kept by a restore; and, once made (make), the core's seed, the image (image_id, else
# the one the release published, else its disk registered here), a security group from the
# seed's ports, the server, and the core's install. No DNS record is made here: the root makes
# them from `address` and `address6`.

locals {
  hostname = coalesce(var.hostname, var.name)
  # The image's source, decided at plan (a count): the seed, which names a published image, is
  # unknown until it is made. image_id; else, with bucket, the disk registered here; else the
  # image the release's ship published (the seed's disk.scaleway.cloud_image).
  register  = var.make && var.image_id == "" && var.bucket != ""
  published = var.make && var.image_id == "" && var.bucket == ""
  region    = regex("^([a-z]+-[a-z]+)-[0-9]+$", var.zone)[0]
}

# ---------------------------------------------------------------- reserved: the addresses

# Made after the root's gate (a reference: its checks refuse a create first), before any VM, so
# another box's inputs can name them; never in `remake`, so a restore keeps them.
resource "scaleway_instance_ip" "v4" {
  type = "routed_ipv4"
  zone = var.zone
  tags = local.tags
  lifecycle {
    precondition {
      condition     = var.gate == null || var.gate != ""
      error_message = "gate: the root's gate's id, or null."
    }
  }
}

# A /64 routed to the server, which addresses itself from it by SLAAC (the seed's ipv6).
resource "scaleway_instance_ip" "v6" {
  count = var.ipv6 ? 1 : 0
  type  = "routed_ipv6"
  zone  = var.zone
  tags  = local.tags
  lifecycle {
    precondition {
      condition     = var.gate == null || var.gate != ""
      error_message = "gate: the root's gate's id, or null."
    }
  }
}

# ---------------------------------------------------------------- made: the core

locals {
  server_address = "${var.self_address}.scaleway_instance_server.vm[0]"
  # What a restore replaces on Scaleway: the server, and the image this module registered (its
  # upload and snapshot too). The core adds its seed, install and disk directory.
  remake_scaleway = concat(
    [local.server_address, "${var.self_address}.terraform_data.first_boot[0]"],
    local.register ? [
      "${var.self_address}.scaleway_object.disk[0]",
      "${var.self_address}.scaleway_block_snapshot.disk[0]",
      "${var.self_address}.scaleway_instance_image.disk[0]",
    ] : [],
  )
}

module "core" {
  source = "../.."
  count  = var.make ? 1 : 0

  self_address   = "${var.self_address}.module.core[0]"
  platform       = "scaleway"
  address        = scaleway_instance_ip.v4.address
  server_id      = scaleway_instance_server.vm[0].id
  server_address = local.server_address
  power          = local.running ? "on" : "off"
  remake_extra   = concat(local.remake_scaleway, var.remake_extra)
  gate           = var.gate
  disk_dir       = local.register ? var.disk_dir : null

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
  seed    = var.make ? module.core[0].seed : null
  app_gib = var.make ? try(local.seed.size.app_gib.recommended, local.seed.app_gib) : 0
  # The disk: the OS's and the app's recommended space, never under the seed's disk_gib (the
  # provider's: never under the image's own size).
  disk_gib = var.make ? max(
    local.seed.disk["scaleway"].os_gib + local.app_gib,
    coalesce(try(local.seed.disk["scaleway"].disk_gib, null), 0),
  ) : 0
}

# ---------------------------------------------------------------- made: create-time signals

# Each is made again with what it watches, its input the plan's time, kept: its output equals
# plantimestamp() in the plan (and apply) that makes it alone. Unknown in that plan, so a
# condition on it is checked at apply, before what depends on it.

# The server's first boot: made with it, and by a restore (in remake). The VM is started then,
# whatever power says, so the install can run. Made after everything the server is made from (the
# size gate, the registered image, the security group, the addresses), just before the server,
# which its state needs: an apply refused or failed before then leaves no record, and its retry
# is a first boot still. A failed create of the server itself (a type out of stock after the size
# gate, a quota) leaves it: README, Scaleway's Power, names the retry.
resource "terraform_data" "first_boot" {
  count = var.make ? 1 : 0
  input = plantimestamp()
  lifecycle {
    ignore_changes = [input]
    # Made after the seed too: a reference to it, as depends_on = [module.core] would cycle (the
    # core's install takes the power, which reads this record). The seed's id is never null.
    precondition {
      condition     = local.seed.id != null
      error_message = "The seed has no id."
    }
  }
  depends_on = [terraform_data.size, scaleway_instance_image.disk, scaleway_instance_security_group.vm, scaleway_instance_ip.v4, scaleway_instance_ip.v6]
}

# The instance type taken: made at the create and at each change of type (a resize). Scaleway's
# stock and the release's least size are refused then alone, never in an existing box's plans
# (power, upgrade, restore), where they are warnings (check.instance_type).
resource "terraform_data" "sized" {
  count            = var.make ? 1 : 0
  triggers_replace = [var.instance_type]
  input            = plantimestamp()
  lifecycle {
    ignore_changes = [input]
  }
}

locals {
  booting = var.make ? terraform_data.first_boot[0].output == plantimestamp() : false
  # The server runs when power is on, and for its first boot whatever power says (the install
  # runs then): the server is given it, and so is the install, which records it (core `power`).
  running = var.power == "on" || local.booting
  sizing  = var.make ? terraform_data.sized[0].output == plantimestamp() : false
}

# ---------------------------------------------------------------- made: the size gate

# The instance type as Scaleway offers it in the zone, read at each plan of a made box: a type at
# its end of service is still listed (end_of_service), but one Scaleway takes out of its API
# altogether fails the plan (README, "Limits"). At a create or resize, under the release's least
# size or out of stock is refused before the disk is uploaded or the server made or resized.
data "scaleway_instance_server_type" "vm" {
  count = var.make ? 1 : 0
  name  = var.instance_type
  zone  = var.zone
}

resource "terraform_data" "size" {
  count = var.make ? 1 : 0
  input = [var.instance_type, local.disk_gib]

  lifecycle {
    # The seed is made once (ignore_changes): its hostname is the VM's from its creation.
    precondition {
      condition     = local.seed.hostname == local.hostname
      error_message = "The VM is ${local.seed.hostname} from its creation (its seed): give that hostname back, or remove the box and make it again."
    }
    precondition {
      condition     = !local.sizing || (data.scaleway_instance_server_type.vm[0].cpu >= try(local.seed.size.cpus.min, 1) && data.scaleway_instance_server_type.vm[0].ram >= try(local.seed.size.memory_mib.min, 1024) * 1048576)
      error_message = "${var.instance_type} (${data.scaleway_instance_server_type.vm[0].cpu} vCPUs, ${floor(data.scaleway_instance_server_type.vm[0].ram / 1073741824)} GiB) is under the release's least size (stowage_vm_seed's size.min): pick a larger type."
    }
    precondition {
      condition     = !local.sizing || data.scaleway_instance_server_type.vm[0].availability != "shortage"
      error_message = "${var.instance_type} is out of stock in ${var.zone}: pick another type or zone."
    }
  }

  depends_on = [terraform_data.sized]
}

check "instance_type" {
  assert {
    condition     = !var.make || try(data.scaleway_instance_server_type.vm[0].cpu >= try(local.seed.size.cpus.recommended, 0) && data.scaleway_instance_server_type.vm[0].ram >= try(local.seed.size.memory_mib.recommended, 0) * 1048576, true)
    error_message = "${var.instance_type} is under the release's recommended size (stowage_vm_seed's size.recommended)."
  }
  assert {
    condition     = !var.make || try(data.scaleway_instance_server_type.vm[0].availability != "shortage" && !data.scaleway_instance_server_type.vm[0].end_of_service, true)
    error_message = "${var.instance_type} is out of stock or at its end of service in ${var.zone}: the box runs, but a resize or a restore may not find one."
  }
}

# ---------------------------------------------------------------- made: the image

# This state's own key in every name it makes in the bucket and the zone: two deployments sharing
# a bucket never manage the same object or image.
resource "terraform_data" "state_key" {
  count = local.register ? 1 : 0
  input = var.name
}

# Scaleway's provider reads an empty tag list back as null (an inconsistent result after apply),
# and S3 refuses an object tag without a value: no tags is null, never [], and each object tag is
# the tag itself with the value "true". The block snapshot's update sends an empty list for a null
# one, so a change to no tags clears its tags. Each tag once: the API keeps a tag once.
locals {
  tags        = length(var.tags) > 0 ? distinct(var.tags) : null
  object_tags = length(var.tags) > 0 ? { for t in distinct(var.tags) : t => "true" } : null
}

locals {
  image_tag = local.register ? "${substr(local.seed.disk_file.sha256, 0, 12)}-${substr(replace(terraform_data.state_key[0].id, "-", ""), 0, 8)}" : ""
}

resource "scaleway_object" "disk" {
  count      = local.register ? 1 : 0
  bucket     = var.bucket
  region     = local.region
  key        = "stowage/${var.name}-${local.image_tag}.qcow2"
  file       = local.seed.disk_file.path
  hash       = local.seed.disk_file.sha256
  visibility = "private"
  tags       = local.object_tags

  timeouts {
    create = "60m"
  }

  lifecycle {
    precondition {
      condition     = var.bucket != ""
      error_message = "bucket: an Object Storage bucket in ${local.region}, to register the release's disk (or give image_id)."
    }
    # Object Storage's tagging limits, checked at plan: refused at the upload, the box's addresses
    # and security group would already be made.
    precondition {
      condition     = length(distinct(var.tags)) <= 10 && alltrue([for t in var.tags : can(regex("^[\\p{L}\\p{N} +\\-=._:/@]{1,128}$", t))])
      error_message = "tags: at most 10, each 1 to 128 letters, digits, spaces or + - = . _ : / @ (Object Storage's object tags, which the uploaded disk carries)."
    }
  }

  depends_on = [terraform_data.size]
}

resource "scaleway_block_snapshot" "disk" {
  count = local.register ? 1 : 0
  name  = "${var.name}-${local.image_tag}"
  zone  = var.zone
  tags  = local.tags

  import {
    bucket = scaleway_object.disk[0].bucket
    key    = scaleway_object.disk[0].key
  }

  timeouts = {
    create = "60m"
  }
}

resource "scaleway_instance_image" "disk" {
  count          = local.register ? 1 : 0
  name           = "${var.name}-${local.image_tag}"
  zone           = var.zone
  root_volume_id = scaleway_block_snapshot.disk[0].id
  architecture   = "x86_64"
  tags           = local.tags
}

# The image the release's ship published in the zone (its name the seed's disk.scaleway.cloud_image).
data "scaleway_instance_image" "release" {
  count        = local.published ? 1 : 0
  name         = local.seed.disk["scaleway"].cloud_image
  zone         = var.zone
  architecture = "x86_64"
  latest       = true

  lifecycle {
    precondition {
      condition     = try(local.seed.disk["scaleway"].cloud_image, null) != null && try(local.seed.disk["scaleway"].cloud_image, "") != ""
      error_message = "The release publishes no Scaleway image (its seed names no disk.scaleway.cloud_image): give bucket, to register it from the release's disk, or image_id."
    }
  }
}

# ---------------------------------------------------------------- made: firewall and server

# The ports Scaleway's firewall opens, each from its sources: port_sources' (whether the seed
# opens the port or not: the seed's list is its first boot's), else the seed's.
locals {
  # One key per port, whatever the entries the seed gives it (one per family, say).
  seed_ports = var.make ? { for k, s in { for p in local.seed.firewall.open_ports : "${lower(p.protocol)}/${p.port}" => p.sources... } : k => distinct(flatten(s)) } : {}
  open_ports = flatten([
    for k, sources in merge(local.seed_ports, var.port_sources) : [
      for s in sources : { protocol = upper(split("/", k)[0]), port = tonumber(split("/", k)[1]), source = s }
    ]
  ])
}

# Inbound: SSH from ssh_sources, each open port from its sources, nothing else; the VM's own
# firewall narrows them again.
resource "scaleway_instance_security_group" "vm" {
  count                   = var.make ? 1 : 0
  name                    = var.name
  zone                    = var.zone
  stateful                = true
  inbound_default_policy  = "drop"
  outbound_default_policy = "accept"
  tags                    = local.tags

  dynamic "inbound_rule" {
    for_each = var.ssh_sources
    content {
      action   = "accept"
      protocol = "TCP"
      port     = 22
      ip_range = inbound_rule.value
    }
  }

  dynamic "inbound_rule" {
    for_each = local.open_ports
    content {
      action   = "accept"
      protocol = inbound_rule.value.protocol
      port     = inbound_rule.value.port
      ip_range = inbound_rule.value.source
    }
  }

  depends_on = [terraform_data.size]
}

resource "scaleway_instance_server" "vm" {
  count = var.make ? 1 : 0
  name  = var.name
  zone  = var.zone
  type  = var.instance_type
  image = local.register ? scaleway_instance_image.disk[0].id : local.published ? data.scaleway_instance_image.release[0].id : var.image_id
  # The IPv4 address first, then the IPv6 prefix: Scaleway configures a routed IPv6 attached after
  # a routed IPv4.
  ip_ids            = concat([scaleway_instance_ip.v4.id], scaleway_instance_ip.v6[*].id)
  security_group_id = scaleway_instance_security_group.vm[0].id
  tags              = local.tags

  # Scaleway sizes volumes in GB (10^9 bytes), the release in GiB: rounded up.
  root_volume {
    volume_type = "sbs_volume"
    size_in_gb  = ceil(local.disk_gib * 1.073741824)
  }

  user_data = {
    cloud-init = module.core[0].user_data
  }

  # Powered off: its disk and addresses kept, its compute not billed. Started at its first boot
  # (a create, a restore) whatever power says, so the install runs: power off applies from the
  # next apply.
  state = local.running ? "started" : "stopped"

  lifecycle {
    # A later release reaches the VM as an upgrade, never as a replacement.
    ignore_changes = [image, user_data]
  }

  depends_on = [terraform_data.size]
}
