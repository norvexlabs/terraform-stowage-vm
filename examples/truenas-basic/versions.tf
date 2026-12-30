terraform {
  required_version = ">= 1.11.0"

  # Root contract rule 1: an empty backend block, the rest given by stowage-deploy
  # (`tofu init -backend-config=…`). The state's encryption comes through TF_ENCRYPTION (rule 2).
  backend "s3" {}

  required_providers {
    # Pinned exactly, with its checksums (linux and darwin, amd64 and arm64) in .terraform.lock.hcl.
    truenas = {
      source  = "truenas/truenas"
      version = "1.9.3"
    }
    # Not in a registry yet: its signed release installed into OpenTofu's local mirror. Its
    # checksums are written into .terraform.lock.hcl from that release, not before it.
    stowage = {
      source  = "norvexlabs/stowage"
      version = "0.24.0"
    }
  }
}

# The host's endpoint and API key come from the environment (TRUENAS_ENDPOINT, TRUENAS_API_KEY),
# never from a file; the module's `vm truenas` steps and stowage_truenas_vm_stop (at a destroy)
# read the same two. With insecure = true, export TRUENAS_INSECURE_SKIP_VERIFY=1 too: the stop
# reads it from the environment alone.
provider "truenas" {
  insecure = var.insecure
}

# The release registry's pull account; every installer must be signed with one of the keys.
provider "stowage" {
  username    = var.registry_pull_user
  password    = var.registry_pull_password
  public_keys = [for f in var.release_public_key_files : file(pathexpand(f))]
  # The key every install is logged in with: given here, no state holds its path.
  private_key_file = var.ssh_key_file
}
