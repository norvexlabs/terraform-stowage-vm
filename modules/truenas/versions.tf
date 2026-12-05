terraform {
  required_version = ">= 1.11.0"
  required_providers {
    truenas = {
      source  = "truenas/truenas"
      version = "~> 1.9.3"
    }
    stowage = {
      source  = "norvexlabs/stowage"
      version = "~> 0.14.0"
    }
  }
}
