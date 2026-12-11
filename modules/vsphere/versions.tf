terraform {
  required_version = ">= 1.11.0"
  required_providers {
    vsphere = {
      source  = "vmware/vsphere"
      version = "~> 2.18.0"
    }
    stowage = {
      source  = "norvexlabs/stowage"
      version = "~> 0.18.0"
    }
  }
}
