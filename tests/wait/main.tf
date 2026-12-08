# A test helper: a second passes. plantimestamp() is to the second, and a box's create-time
# signals (terraform_data.first_boot, .sized) tell a create's plan from a later one by it: runs
# after a create wait here, as any real plan after a create comes later.
resource "terraform_data" "wait" {
  triggers_replace = [timestamp()]
  provisioner "local-exec" {
    command = "sleep 1.1"
  }
}

# The test files' mocked providers are given to every run's module: named here as there.
terraform {
  required_providers {
    scaleway = {
      source = "scaleway/scaleway"
    }
    stowage = {
      source = "norvexlabs/stowage"
    }
    truenas = {
      source = "truenas/truenas"
    }
    vsphere = {
      source = "vmware/vsphere"
    }
  }
}
