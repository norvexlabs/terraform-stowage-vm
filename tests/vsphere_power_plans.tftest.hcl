# modules/vsphere's power plans, offline, for tests/power-plans.sh: an assertion cannot tell a
# replace from an update, so the script reads these runs' plans in `tofu test -verbose` and checks
# what each plans for stowage_vm_power and the VM. Mocked as tests/vsphere.tftest.hcl; one state:
# made, then a power-only plan (-refresh=false, as stowage-deploy plans it), powered off, and a
# change of the VM while off.

mock_provider "vsphere" {
  mock_data "vsphere_datacenter" {
    defaults = { id = "datacenter-3" }
  }
  mock_data "vsphere_compute_cluster" {
    defaults = { id = "domain-c8", resource_pool_id = "resgroup-9" }
  }
  mock_data "vsphere_host" {
    defaults = { id = "host-12", resource_pool_id = "resgroup-13" }
  }
  mock_data "vsphere_datastore" {
    defaults = { id = "datastore-14" }
  }
  mock_data "vsphere_network" {
    defaults = { id = "network-15" }
  }
  # vsphere_file's id is its datastore path: the same for a rebuild of the same seed.
  mock_resource "vsphere_file" {
    defaults = { id = "[ds1] dc1/stowage/seed.iso" }
  }
  mock_resource "vsphere_virtual_machine" {
    defaults = { id = "4210a3d2-0000-4000-8000-000000000001", moid = "vm-42" }
  }
}

mock_provider "stowage" {
  mock_resource "stowage_vm_seed" {
    defaults = {
      name             = "example"
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      capabilities     = ["ssh-allow", "vsphere-power"]
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      app_gib          = 20
      disk             = { vmware = { format = "ova", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 40, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.ova", format = "ova", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 40, disk_gib = 42 }
      size = {
        cpus       = { min = 2, recommended = 2 }
        memory_mib = { min = 2048, recommended = 4096 }
        app_gib    = { min = 10, recommended = 20 }
      }
      firewall = { ssh_sources = ["203.0.113.0/24"], open_ports = [] }
    }
  }
  mock_resource "stowage_vm_power" {
    defaults = { id = "vm-42" }
  }
}

variables {
  self_address = "module.app"
  name         = "demo1"
  datacenter   = "dc1"
  cluster      = "cluster1"
  esxi_host    = "esx1.example.net"
  datastore    = "ds1"
  network      = "VM Network"
  address      = "192.0.2.10/24"
  gateway      = "192.0.2.1"
  dns          = ["192.0.2.1"]
  disk_dir     = ".terraform/test-disk-dir"
  seed_dir     = ".terraform/test-seed-dir-power"
  installer    = "registry.example.net/ex/ex-installer@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  ssh_key_file = "tests/fixtures/id_test"
  ssh_sources  = ["203.0.113.0/24"]
  domains      = { console = "console.demo.example.net" }
  remake_extra = ["terraform_data.created"]
}

run "made" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
}

run "a_second_after_the_create" {
  command = apply
  module {
    source = "./tests/wait"
  }
}

run "power_only_plan" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  plan_options {
    refresh = false
  }
  variables {
    power = "off"
  }
}

run "powered_off" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
  plan_options {
    refresh = false
  }
  variables {
    power = "off"
  }
}

run "vm_change_while_off_plan" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    power = "off"
    cpus  = 4
  }
}
