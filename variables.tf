# The cloud-agnostic core's inputs. A cloud module (modules/<cloud>) gives the facts only it knows
# (platform, address, server id and address, its own remake addresses); the root gives the rest,
# by the names of the root contract where it names them.

# ---------------------------------------------------------------- where the core sits

variable "self_address" {
  description = "This module instance's own address as a root sees it, e.g. `module.app.module.core[0]` (README, \"The self_address convention\"): the prefix of every address `box` names."
  type        = string
  validation {
    condition     = can(regex("^module\\.[A-Za-z_][A-Za-z0-9_-]*(\\[([0-9]+|\"[^\"]+\")\\])?(\\.module\\.[A-Za-z_][A-Za-z0-9_-]*(\\[([0-9]+|\"[^\"]+\")\\])?)*$", var.self_address))
    error_message = "self_address: a module address, `module.<name>[<key>]` repeated with dots (e.g. module.app.module.core[0])."
  }
}

variable "platform" {
  description = "The seed's and the install's platform (`scaleway`, `libvirt`, …): given by the cloud module."
  type        = string
}

variable "address" {
  description = "The VM's public address, which SSH reaches (the cloud's reserved address): the install's host and `box.address`."
  type        = string
}

variable "server_id" {
  description = "The cloud server's id: the install waits for it (a dependency, never read otherwise)."
  type        = string
}

variable "server_address" {
  description = "The full resource address of the server a power change changes (`box.server`), e.g. `module.app.scaleway_instance_server.vm`."
  type        = string
}

variable "power" {
  description = "The box's power, as the cloud module gives its server: the install's `power`, so that a stopped VM is planned without reaching it (no refresh, no change it would apply)."
  type        = string
  default     = "on"
  nullable    = false
  validation {
    condition     = contains(["on", "off"], var.power)
    error_message = "power: on or off."
  }
}

variable "remake_extra" {
  description = "Full resource addresses a restore replaces besides the seed, the install and the disk directory: the cloud's server and image, and the root's create gate. Never a reserved address or its DNS record."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "gate" {
  description = "A value the seed is made after (the root's create checks, e.g. a terraform_data's id): a dependency alone, never read. null: none."
  type        = string
  default     = null
}

# ---------------------------------------------------------------- the release and its first boot

variable "installer" {
  description = "The release's installer by digest (the contract's `installers[<box>]`), as stowage_vm_seed's `installer` takes it: its release is the VM's first."
  type        = string
  nullable    = false
}

variable "release_version" {
  description = "The release the VM runs: a later one upgrades it. null: the seed's (the installer's)."
  type        = string
  default     = null
}

variable "hostname" {
  description = "The VM's host name (the seed's). The seed is made once: a later one is refused by the cloud module."
  type        = string
}

variable "user" {
  description = "The VM's administrator, who logs in over SSH (and nothing else)."
  type        = string
  default     = "ops"
  nullable    = false
}

variable "ssh_key_file" {
  description = "The administrator's SSH private key on this machine: its `.pub`, read here, is the seed's key. The private key itself is the provider's to be given, by the root: its private_key_file, or STOWAGE_PRIVATE_KEY_FILE."
  type        = string
  nullable    = false
}

variable "ssh_sources" {
  description = "The CIDRs SSH answers from, each written masked, as stowage_vm_install's `ssh_allow` takes them (the provider refuses another form): the seed's first-boot list, then the install's `ssh_allow`, kept on the VM."
  type        = list(string)
  validation {
    condition     = var.ssh_sources != null
    error_message = "ssh_sources: the CIDRs SSH answers from, never null."
  }
}

variable "network" {
  description = "The VM's static addressing (the seed's `network = \"static\"`): `address` with its prefix (`192.0.2.10/24`), `gateway`, `dns`. null: DHCP."
  type = object({
    address = string
    gateway = string
    dns     = list(string)
  })
  default = null
  validation {
    condition     = var.network == null ? true : can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/([1-9]|[12][0-9]|3[0-2])$", var.network.address)) && can(cidrhost(var.network.address, 0)) && can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.network.gateway)) && can(cidrhost("${var.network.gateway}/32", 0)) && length(var.network.dns) > 0
    error_message = "network: address an IPv4 address with its prefix (192.0.2.10/24), gateway an IPv4 address, dns one server at least."
  }
}

variable "interfaces" {
  description = "The NICs the release names, role → spec (the seed's `interfaces`: `mac=…`, `static,address=…`, `attach=…`). null: none."
  type        = map(string)
  default     = null
}

variable "timezone" {
  description = "The VM's IANA time zone (the seed's). null: UTC."
  type        = string
  default     = null
}

variable "ipv6" {
  description = "Turn IPv6 on in the seed (the VM's link and the stack's network)."
  type        = bool
  default     = false
  nullable    = false
}

variable "stack_ipv6" {
  description = "IPv6 on the stack's network apart from the VM link's (the seed's `stack_ipv6`): true with `ipv6 = false` gives the stack IPv6 alone, so the front serves a client reaching the VM over an overlay interface (a mesh VPN) by its own IPv6 address while the link stays IPv4; false with `ipv6` gives the link's alone. null follows `ipv6`. Needs a release built by Stowage 0.67.0 or later."
  type        = bool
  default     = null
}

variable "add_hosts" {
  description = "Host records the VM and its stack resolve, name → IP (the seed's `add_hosts`). null: none."
  type        = map(string)
  default     = null
}

variable "tls" {
  description = "The front's TLS mode: acme, dns-cloudflare, internal or byo. null: the release's default."
  type        = string
  default     = null
}

variable "domains" {
  description = "Route → domain the release serves: the seed's and the install's, and `box.names`."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "inputs" {
  description = "The release's non-secret inputs (in the seed's cloud-config and in state)."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "disk_dir" {
  description = "A directory on this machine the release's disk is written into (GBs: never /tmp), made here before the seed: for a cloud module that registers the disk as an image. null: no disk written."
  type        = string
  default     = null
}

# ---------------------------------------------------------------- the install

variable "deletion_protection" {
  description = "While true, a destroy or replace of the install is refused: lifted by an apply of false on the whole unit."
  type        = bool
  default     = true
  nullable    = false
}

variable "allow_rollback" {
  description = "Lets a release_version back to the previous release roll the VM back."
  type        = bool
  default     = false
  nullable    = false
}

variable "allow_metered" {
  description = "true lets an upgrade (a change of release_version), and plan_dry_run's dry run of it, run while the VM's uplink in use is metered, which a VM of a release with uplinks (`host.uplinks`) otherwise refuses. It needs an OS built by Stowage 0.77.0 or later: an older one refuses the upgrade given it, its release unchanged. An older OS refuses it even in a plan that replaces the install (`-replace`), which OpenTofu plans as an upgrade first: take it out for that apply, and give it back after. null or false: not given."
  type        = bool
  default     = null
}

variable "plan_dry_run" {
  description = "A plan changing release_version runs the VM's `upgrade --dry-run` over SSH."
  type        = bool
  default     = true
  nullable    = false
}

variable "secret_inputs" {
  description = "The release's secret inputs by key, given over SSH (never in the seed or state), again whenever secret_inputs_version changes. null: none."
  type        = map(string)
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "secret_inputs_version" {
  description = "Raised, the secret inputs are sent again with the next apply (a write-only value is never compared). null: never sent again."
  type        = number
  default     = null
}

variable "secret_rotations" {
  description = "A number per generated secret: a key's first number is recorded, a raised one rotates that secret in the next apply. null: none."
  type        = map(number)
  default     = null
}

variable "await_secrets" {
  description = "The first install waits for `secrets` (a new install's secrets file the root makes) over SSH. A restore's seed (restore_pending) always waits, for secrets_export. Known at plan: an ephemeral value cannot decide it."
  type        = bool
  default     = false
  nullable    = false
}

variable "secrets" {
  description = "A new install's secrets file (`project`, `secrets`), given to the first install over SSH with await_secrets. Ignored when secrets_export is given."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "secrets_export" {
  description = "This box's decrypted `secrets export`, at a restore's create only (with restore_pending): the install made again takes it, and needs no kit or given material. null otherwise."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "restore_pending" {
  description = "true from a restore's apply until its backup is restored: the replaced seed waits for secrets_export, and no kit is expected."
  type        = bool
  default     = false
  nullable    = false
}

variable "given" {
  description = "What the first install is given in the clear (install --given YAML): write-only. The provider refuses it beside a kit."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "kit" {
  description = "A handoff kit for the first install (its armored text): write-only, needed by the first install alone."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "kit_code" {
  description = "The kit's code: write-only."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "kit_version" {
  description = "Says a kit is given at the first install (any stable name of it): a first install without the kit is then refused, never made without it. Not given to a restore's install (restore_pending). Refused with `given`."
  type        = string
  default     = null
  validation {
    condition     = var.kit_version == null || var.given == null
    error_message = "kit_version with given: kit_version says a kit is expected, and the install takes given material or a kit, never both. Leave kit_version null with given."
  }
}

variable "backup" {
  description = "The install's backup settings (stowage_vm_install's backup). `open`: true, the app may change the backups' destination, recipients and retention too; false, it may not; left out, the install's (it needs a release built by Stowage 0.77.0 or later). null: the install's left as they are."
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
  validation {
    condition     = var.backup == null ? true : (try(var.backup.destination, null) == null) != (try(var.backup.keep_local, null) == null)
    error_message = "backup: give destination or keep_local, one of them."
  }
}

variable "backup_rclone_config" {
  description = "The rclone config of backup.destination: write-only, sent with backup_rclone_config_version."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "backup_rclone_config_version" {
  description = "Raised to send backup_rclone_config again."
  type        = number
  default     = null
}

variable "restore_object" {
  description = "At a restore's create: the backup the install made again loads (its name in backup.destination), once its seal proves it, or unchecked with restore_unrecorded. null: restored by hand."
  type        = string
  default     = null
}

variable "restore_unrecorded" {
  description = "true loads restore_object unchecked when nothing proves it. From Stowage 0.74.0 a backup's seal proves it to an install made from an export (secrets_export) holding STOWAGE_BACKUP_KEY: leave this false then. true is only for an earlier release's backup or export, and only for a backup you made: what it holds runs on the box with the database's rights. A backup that differs from its seal is refused whatever this says."
  type        = bool
  default     = false
  nullable    = false
}

variable "restore_identity" {
  description = "The age identity that decrypts restore_object: used by the create, never kept."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}
