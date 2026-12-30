terraform {
  required_version = ">= 1.11.0"

  # Root contract rule 1: an empty backend block, the rest given by stowage-deploy
  # (`tofu init -backend-config=…`). The state's encryption comes through TF_ENCRYPTION (rule 2).
  backend "s3" {}

  required_providers {
    # Pinned exactly, with its checksums (linux and darwin, amd64 and arm64) in .terraform.lock.hcl.
    scaleway = {
      source  = "scaleway/scaleway"
      version = "2.93.0"
    }
    # Not in a registry yet: its signed release installed into OpenTofu's local mirror. Its
    # checksums are written into .terraform.lock.hcl from that release, not before it.
    stowage = {
      source  = "norvexlabs/stowage"
      version = "0.24.0"
    }
  }
}

# The account comes from the environment (SCW_ACCESS_KEY, SCW_SECRET_KEY), never from a file.
provider "scaleway" {
  zone       = var.zone
  region     = regex("^([a-z]+-[a-z]+)-[0-9]+$", var.zone)[0]
  project_id = var.project == "" ? null : var.project
}

# The release registry's pull account; every installer must be signed with one of the keys.
provider "stowage" {
  username    = var.registry_pull_user
  password    = var.registry_pull_password
  public_keys = [for f in var.release_public_key_files : file(pathexpand(f))]
  # The key every install is logged in with: given here, no state holds its path.
  private_key_file = var.ssh_key_file
}
