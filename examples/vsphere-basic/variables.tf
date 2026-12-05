# The root contract's variables (rule 3), by its names, and the example's own (domains, inputs).

variable "slug" {
  description = "The deployment's slug: the VM's name in vCenter."
  type        = string
}

variable "datastore" {
  description = "The location variable (the descriptor's location_var): the datastore the VM's disk and seed ISO go on."
  type        = string
}

# vCenter's inventory (stowage-deploy's vSphere settings give them; vCenter and its account come
# from the environment).

variable "datacenter" {
  type = string
}

variable "cluster" {
  description = "The compute cluster; null: esxi_host's own resource pool."
  type        = string
  default     = null
}

variable "esxi_host" {
  description = "The ESXi host the OVA is deployed through."
  type        = string
}

variable "folder" {
  type    = string
  default = null
}

variable "network" {
  description = "The port group the VMs' primary NIC attaches to."
  type        = string
}

variable "gateway" {
  type = string
}

variable "dns" {
  type = list(string)
}

variable "power" {
  type    = string
  default = "on"
}

variable "ssh_sources" {
  type = list(string)
}

variable "ssh_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519"
}

variable "user" {
  type    = string
  default = "ops"
}

variable "deletion_protection" {
  type    = bool
  default = true
}

variable "installers" {
  description = "Box name → installer by digest."
  type        = map(string)
}

variable "release_version" {
  type    = string
  default = null
}

variable "secret_inputs_version" {
  type    = number
  default = null
}

variable "secret_rotations" {
  type    = map(number)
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
  })
  default = null
}

variable "secrets_export" {
  description = "Box name → its decrypted secrets export, at a restore only."
  type        = map(string)
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "restore_pending" {
  type    = bool
  default = false
}

variable "registry_pull_user" {
  type    = string
  default = null
}

variable "registry_pull_password" {
  type      = string
  default   = null
  sensitive = true
}

variable "release_public_key_files" {
  type = list(string)
}

variable "disk_dir" {
  type    = string
  default = "~/.cache/terraform-stowage-vm/disks"
}

# ---------------------------------------------------------------- the example's own

variable "addresses" {
  description = "Box name → its static IPv4 address with its prefix, out of every DHCP pool."
  type        = map(string)
}

variable "make" {
  description = "false: the box's address reserved, its VM not made yet."
  type        = bool
  default     = true
}

variable "domains" {
  type    = map(string)
  default = {}
}

variable "inputs" {
  type    = map(string)
  default = {}
}

variable "secret_inputs" {
  type      = map(string)
  default   = null
  sensitive = true
  ephemeral = true
}
