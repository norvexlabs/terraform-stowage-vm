terraform {
  required_version = ">= 1.11.0"
  required_providers {
    # Not in a registry yet: its signed release installed into OpenTofu's local mirror. The
    # module is written against 0.17.0's schema; a 0.x minor may break it.
    stowage = {
      source  = "norvexlabs/stowage"
      version = "~> 0.17.0"
    }
  }
}
