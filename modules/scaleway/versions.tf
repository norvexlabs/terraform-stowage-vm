terraform {
  required_version = ">= 1.11.0"
  required_providers {
    scaleway = {
      source  = "scaleway/scaleway"
      version = "~> 2.93"
    }
    stowage = {
      source  = "norvexlabs/stowage"
      version = "~> 0.14.0"
    }
  }
}
