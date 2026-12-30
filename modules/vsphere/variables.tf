# One box on VMware vSphere (vCenter). The vSphere side's own inputs first, then those passed to the
# core (../../variables.tf describes them at length).

# ---------------------------------------------------------------- where the module sits

variable "self_address" {
  description = "This module instance's address as the root calls it: `module.<name>`, with its key when repeated (`module.relay[\"r1\"]`). Every address in `box` starts with it (README, \"The self_address convention\")."
  type        = string
  validation {
    condition     = can(regex("^module\\.[A-Za-z_][A-Za-z0-9_-]*(\\[([0-9]+|\"[^\"]+\")\\])?(\\.module\\.[A-Za-z_][A-Za-z0-9_-]*(\\[([0-9]+|\"[^\"]+\")\\])?)*$", var.self_address))
    error_message = "self_address: the module's address as the root calls it, e.g. module.app or module.relay[\"r1\"]."
  }
}

variable "make" {
  description = "false: the box is reserved, its address given and nothing made or read (no seed, ISO, VM or install; `box.made` false). true: the VM is made at that address."
  type        = bool
  default     = true
  nullable    = false
}

variable "power" {
  description = "on, or off with the VM's disk kept: stowage_vm_power's (the guest shut down through VMware Tools, forced off after shutdown_timeout), and the install's record of it. The VM's first boot (a create, a restore) runs whatever power says. A change of the VM while it is off boots it (vmware/vsphere's update powers it on), and the same apply powers it off again: change the VM while it is on."
  type        = string
  default     = "on"
  nullable    = false
  validation {
    condition     = contains(["on", "off"], var.power)
    error_message = "power: on or off."
  }
}

variable "shutdown_timeout" {
  description = "How long the guest's shutdown may take at power off before the VM is forced off (stowage_vm_power's shutdown_timeout): a Go duration past zero (`90s`, `5m`), at least a minute under power_timeout (9m at most with its default, 10m), which the provider refuses otherwise."
  type        = string
  default     = "5m"
  nullable    = false
}

variable "power_timeout" {
  description = "How long stowage_vm_power's power on or off may take (its timeouts.create and .update), a Go duration: at least a minute longer than shutdown_timeout. null: the provider's, 10m."
  type        = string
  default     = null
  validation {
    condition     = var.power_timeout != ""
    error_message = "power_timeout: a Go duration (`20m`), or null (the provider's, 10m)."
  }
}

variable "force_off" {
  description = "Whether power off forces the VM off when its guest's shutdown runs out of time, VMware Tools do not run, or it is suspended (stowage_vm_power's force_off). false: that apply fails instead, the VM left as it is."
  type        = bool
  default     = true
  nullable    = false
}

variable "gate" {
  description = "A value everything here is made after (the root's create checks, e.g. a terraform_data's id): a dependency alone. Give its address in remake_extra. null: none."
  type        = string
  default     = null
}

variable "remake_extra" {
  description = "Full addresses of the root's own resources a restore of this box replaces too (its create gate). Never an address or DNS record."
  type        = list(string)
  default     = []
  nullable    = false
}

# ---------------------------------------------------------------- vSphere

variable "name" {
  description = "The VM's name in vCenter: letters, digits and `-`, a letter or digit first, 1 to 63. A second box in the datacenter needs its own."
  type        = string
  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9-]{0,62}$", var.name))
    error_message = "name: letters, digits and -, a letter or digit first, 1 to 63."
  }
}

variable "description" {
  description = "The VM's annotation in vCenter."
  type        = string
  default     = ""
  nullable    = false
}

variable "datacenter" {
  description = "The vSphere datacenter (its name or path)."
  type        = string
}

variable "cluster" {
  description = "The compute cluster whose root resource pool the VM runs in. null: the root resource pool of `esxi_host` (a host outside any cluster)."
  type        = string
  default     = null
}

variable "esxi_host" {
  description = "The ESXi host the OVA is deployed through (its name in vCenter). Read at the deployment alone: DRS may move the VM after it."
  type        = string
}

variable "datastore" {
  description = "The datastore the VM's disk and its seed ISO go on (its name). Read at the deployment for the disk: Storage DRS may move it after."
  type        = string
}

variable "folder" {
  description = "The VM folder, relative to the datacenter's VM folder. null: the datacenter's root."
  type        = string
  default     = null
}

variable "seed_dir" {
  description = "A directory on this machine the seed ISO is built in (0700), from its build until its upload to the datastore, which removes it. Recorded as given (`~/…`)."
  type        = string
  default     = "~/.cache/terraform-stowage-vm/seeds"
  nullable    = false
}

variable "address" {
  description = "The VM's static IPv4 address on its primary NIC's network, with its prefix (`192.0.2.10/24`): SSH's host and `box.address`. Kept out of every DHCP pool: the VM keeps it through a restore."
  type        = string
  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/([1-9]|[12][0-9]|3[0-2])$", var.address)) && can(cidrhost(var.address, 0))
    error_message = "address: an IPv4 address with its prefix, 1 to 32 (192.0.2.10/24)."
  }
}

variable "gateway" {
  description = "The primary network's IPv4 gateway."
  type        = string
  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.gateway)) && can(cidrhost("${var.gateway}/32", 0))
    error_message = "gateway: an IPv4 address."
  }
}

variable "dns" {
  description = "The DNS servers the VM resolves with."
  type        = list(string)
  validation {
    condition     = length(var.dns) > 0
    error_message = "dns: one server at least."
  }
}

variable "network" {
  description = "The vSphere network (port group) the primary NIC attaches to, by name or path."
  type        = string
}

variable "primary_role" {
  description = "The release's role for the primary NIC (its `host.interfaces`, e.g. `uplink`), which the seed names by its MAC. null: the release declares no NIC role."
  type        = string
  default     = null
  validation {
    condition     = var.primary_role == null || can(regex("^[a-z][a-z0-9_-]*$", coalesce(var.primary_role, "-")))
    error_message = "primary_role: a role name (lower-case letters, digits, _ and -, a letter first), or null."
  }
}

variable "extra_nics" {
  description = "Secondary NICs by the release's role: `network`, the vSphere network (port group); `address`, a static IPv4 address with its prefix, or null for none."
  type = map(object({
    network = string
    address = optional(string)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = alltrue([for n in values(var.extra_nics) : n.address == null || can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/([1-9]|[12][0-9]|3[0-2])$", coalesce(n.address, "-"))) && can(cidrhost(coalesce(n.address, "-"), 0))])
    error_message = "extra_nics: an address is an IPv4 address with its prefix (198.51.100.10/24), or null."
  }
  validation {
    condition     = var.primary_role != null || length(var.extra_nics) == 0
    error_message = "extra_nics needs primary_role: the seed names a release's NICs by role, the primary's included."
  }
  validation {
    condition     = var.primary_role == null || !contains(keys(var.extra_nics), coalesce(var.primary_role, "-"))
    error_message = "extra_nics names the primary's role (primary_role): give a secondary NIC a role of its own."
  }
}

variable "macs" {
  description = "A NIC's MAC by role (`primary_role`, or `primary` without one; each `extra_nics` role), lower case, in vSphere's range for static MACs, 00:50:56:00:00:00 to 00:50:56:3f:ff:ff (a MAC vCenter generated is outside it). A role not given takes one derived from address and the role in that range (22 bits), the same on every plan: give macs on a port group many boxes share."
  type        = map(string)
  default     = {}
  nullable    = false
  validation {
    condition     = alltrue([for m in values(var.macs) : can(regex("^00:50:56:[0-3][0-9a-f]:[0-9a-f]{2}:[0-9a-f]{2}$", m))])
    error_message = "macs: each a lower-case MAC in vSphere's range for static MACs, 00:50:56:00:00:00 to 00:50:56:3f:ff:ff (vCenter refuses a static MAC outside it)."
  }
  validation {
    condition     = length(setsubtract(keys(var.macs), concat([coalesce(var.primary_role, "primary")], keys(var.extra_nics)))) == 0
    error_message = "macs names a role that is neither the primary's (primary_role, or `primary`) nor an extra NIC's."
  }
  validation {
    condition     = length(distinct(values(var.macs))) == length(var.macs)
    error_message = "macs: two roles share a MAC; give each its own."
  }
}

variable "cpus" {
  description = "vCPUs. null: the release's recommended."
  type        = number
  default     = null
}

variable "memory_mib" {
  description = "Memory in MiB. null: the release's recommended."
  type        = number
  default     = null
}

variable "disk_gib" {
  description = "The disk's size in GiB, a whole number. null: the release's (os_gib plus the recommended app_gib, never under the OVA's capacity, image_gib). It only grows: vSphere refuses to shrink a disk."
  type        = number
  default     = null
  validation {
    condition     = var.disk_gib == null || try(floor(var.disk_gib) == var.disk_gib, false)
    error_message = "disk_gib: a whole number of GiB, or null."
  }
}

variable "disk_dir" {
  description = "A directory on this machine the release's disk (its OVA) is written into (GBs: never /tmp). Recorded as given (`~/…`)."
  type        = string
  default     = "~/.cache/terraform-stowage-vm/disks"
  nullable    = false
}

variable "ipv6" {
  description = "Turn IPv6 on in the seed (by SLAAC on the primary network)."
  type        = bool
  default     = false
  nullable    = false
}

variable "stack_ipv6" {
  description = "IPv6 on the stack's network apart from the VM link's (the seed's `stack_ipv6`): true with `ipv6 = false` gives the stack IPv6 alone, so the front serves a client reaching the VM over an overlay interface (a mesh VPN) by its own IPv6 address while the primary network stays IPv4; false with `ipv6` gives the link's alone. null follows `ipv6`. Needs a release built by Stowage 0.67.0 or later."
  type        = bool
  default     = null
}

variable "timezone" {
  description = "The VM's IANA time zone. null: UTC."
  type        = string
  default     = null
}

# ---------------------------------------------------------------- the core's (../../variables.tf)

variable "installer" {
  type = string
}

variable "release_version" {
  type    = string
  default = null
}

variable "hostname" {
  description = "The VM's host name. null: name, lower-cased."
  type        = string
  default     = null
}

variable "user" {
  type     = string
  default  = "ops"
  nullable = false
}

variable "ssh_key_file" {
  type     = string
  nullable = false
}

variable "ssh_sources" {
  description = "The CIDRs SSH answers from, each written masked, as stowage_vm_install's `ssh_allow` takes them (the provider refuses another form): the seed's and the VM's own (kept by the install)."
  type        = list(string)
  validation {
    condition     = var.ssh_sources != null
    error_message = "ssh_sources: the CIDRs SSH answers from, never null."
  }
}

variable "add_hosts" {
  type    = map(string)
  default = null
}

variable "tls" {
  type    = string
  default = null
}

variable "domains" {
  type     = map(string)
  default  = {}
  nullable = false
}

variable "inputs" {
  type     = map(string)
  default  = {}
  nullable = false
}

variable "deletion_protection" {
  type     = bool
  default  = true
  nullable = false
}

variable "allow_rollback" {
  type     = bool
  default  = false
  nullable = false
}

variable "allow_metered" {
  type    = bool
  default = null
}

variable "plan_dry_run" {
  type     = bool
  default  = true
  nullable = false
}

variable "secret_inputs" {
  type      = map(string)
  default   = null
  sensitive = true
  ephemeral = true
}

variable "secret_inputs_version" {
  type    = number
  default = null
}

variable "secret_rotations" {
  type    = map(number)
  default = null
}

variable "await_secrets" {
  type     = bool
  default  = false
  nullable = false
}

variable "secrets" {
  type      = string
  default   = null
  sensitive = true
  ephemeral = true
}

variable "secrets_export" {
  description = "This box's decrypted secrets export, at a restore's create only."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "restore_pending" {
  type     = bool
  default  = false
  nullable = false
}

variable "given" {
  type      = string
  default   = null
  sensitive = true
  ephemeral = true
}

variable "kit" {
  type      = string
  default   = null
  sensitive = true
  ephemeral = true
}

variable "kit_code" {
  type      = string
  default   = null
  sensitive = true
  ephemeral = true
}

variable "kit_version" {
  type    = string
  default = null
}

variable "backup" {
  type = object({
    recipients     = list(string)
    destination    = optional(string)
    keep_local     = optional(number)
    retention_days = optional(number)
    schedule       = optional(string)
    profile        = optional(string)
    open           = optional(bool)
  })
  default = null
}

variable "backup_rclone_config" {
  type      = string
  default   = null
  sensitive = true
  ephemeral = true
}

variable "backup_rclone_config_version" {
  type    = number
  default = null
}

variable "restore_object" {
  type    = string
  default = null
}

variable "restore_unrecorded" {
  type     = bool
  default  = false
  nullable = false
}

variable "restore_identity" {
  type      = string
  default   = null
  sensitive = true
  ephemeral = true
}
