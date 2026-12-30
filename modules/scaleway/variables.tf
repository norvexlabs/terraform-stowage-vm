# One box on Scaleway. The Scaleway side's own inputs first, then those passed to the core
# (../../variables.tf describes them at length).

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
  description = "false: the box is reserved, its addresses made and nothing else (no seed, image, server or install; `box.made` false). true: the VM is made at those addresses."
  type        = bool
  default     = true
  nullable    = false
}

variable "power" {
  description = "on: the server runs; off: it is stopped, its disk and addresses kept, its compute not billed. Changes the server (`box.server`) and the install's record of it, which no refresh reaches while off."
  type        = string
  default     = "on"
  nullable    = false
  validation {
    condition     = contains(["on", "off"], var.power)
    error_message = "power: on or off."
  }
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

# ---------------------------------------------------------------- Scaleway

variable "name" {
  description = "The name of the box's Scaleway resources (server, security group, IPs' tags aside, image and upload keys): the slug, or the slug and a suffix (contract rule 10)."
  type        = string
}

variable "zone" {
  description = "The Scaleway zone every resource of the box is made in, e.g. fr-par-1."
  type        = string
  validation {
    condition     = can(regex("^[a-z]+-[a-z]+-[0-9]+$", var.zone))
    error_message = "zone: a Scaleway zone, e.g. fr-par-1."
  }
}

variable "instance_type" {
  description = "The Scaleway instance type (its commercial type), checked against the release's size."
  type        = string
}

variable "ipv6" {
  description = "Reserve a routed IPv6 prefix beside the IPv4 address and turn IPv6 on in the seed."
  type        = bool
  default     = true
  nullable    = false
}

variable "stack_ipv6" {
  description = "IPv6 on the stack's network apart from the VM link's (the seed's `stack_ipv6`): true with `ipv6 = false` gives the stack IPv6 alone, so the front serves a client reaching the VM over an overlay interface (a mesh VPN) by its own IPv6 address while the server's link (no routed prefix reserved) stays IPv4; false with `ipv6` gives the link's alone. null follows `ipv6`. Needs a release built by Stowage 0.67.0 or later."
  type        = bool
  default     = null
}

variable "image_id" {
  description = "A Scaleway image of the release's disk already in the zone (`<zone>/<uuid>`). Empty: with bucket, the disk is registered here; without, the image the release's ship published (the seed's disk.scaleway.cloud_image)."
  type        = string
  default     = ""
  nullable    = false
}

variable "bucket" {
  description = "An Object Storage bucket in the zone's region: with image_id empty, the release's disk is uploaded there and registered as the image (a release that publishes none). Empty: the published image."
  type        = string
  default     = ""
  nullable    = false
}

variable "disk_dir" {
  description = "Where the release's disk is written on this machine before its upload (GBs: never /tmp). Used when image_id is empty."
  type        = string
  default     = "~/.cache/terraform-stowage-vm/disks"
  nullable    = false
}

variable "port_sources" {
  description = "Per port, `<tcp|udp>/<port>` → the sources Scaleway's firewall admits, whether the seed opens the port or not: a narrower list, [] to close it, or a port an input changed since the first boot opens. Others: the seed's."
  type        = map(list(string))
  default     = {}
  nullable    = false
  validation {
    condition     = alltrue([for k in keys(var.port_sources) : try(can(regex("^(tcp|udp)/[1-9][0-9]{0,4}$", k)) && tonumber(split("/", k)[1]) <= 65535, false)])
    error_message = "port_sources: each key <tcp|udp>/<port>, the port 1 to 65535 without leading zeros (one key per port)."
  }
}

variable "tags" {
  description = "Tags on the box's Scaleway resources."
  type        = list(string)
  default     = []
  nullable    = false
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
  description = "The VM's host name. null: name."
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
  description = "The CIDRs SSH answers from, each written masked, as stowage_vm_install's `ssh_allow` takes them (the provider refuses another form): Scaleway's firewall, the seed and the VM's own (kept by the install)."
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
