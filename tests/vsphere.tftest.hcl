# modules/vsphere, offline: mocked vsphere and stowage providers. The seed ISO's build
# (seed-iso.sh, xorriso) and the removal of its local copy run for real, into a directory under
# .terraform/. The plan runs on an empty state come first; then the runs share one state, in order:
# reserved, made, restored, a changed NIC refused.
#
# Mocked providers give a resource the same values whenever it is made, so these runs cannot tell
# a replacement from an update. Nothing here is proved on a live vCenter yet.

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
    defaults = { id = "4210a3d2-0000-4000-8000-000000000001" }
  }
}

mock_provider "stowage" {
  mock_resource "stowage_vm_seed" {
    defaults = {
      name             = "example"
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICzc36zJxWVdRkJrpBjULCBDeG4RTNgtmKaq46v67n+"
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
  seed_dir     = ".terraform/test-seed-dir"
  installer    = "registry.example.net/ex/ex-installer@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  ssh_key_file = "tests/fixtures/id_test"
  ssh_sources  = ["203.0.113.0/24"]
  domains      = { console = "console.demo.example.net" }
  remake_extra = ["terraform_data.created"]
}

# ---------------------------------------------------------------- plans on an empty state

run "the_vm_is_deployed_from_the_ova_with_the_releases_size" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  assert {
    condition     = module.core[0].seed.disk_file.format == "ova" && one(vsphere_virtual_machine.vm[0].ovf_deploy).local_ovf_path == "/d/ex.ova" && one(vsphere_virtual_machine.vm[0].ovf_deploy).ovf_network_map == tomap({ "VM Network" = "network-15" })
    error_message = "the VM is deployed from the seed's OVA, its network mapped to the primary's"
  }
  assert {
    condition     = vsphere_virtual_machine.vm[0].num_cpus == 2 && vsphere_virtual_machine.vm[0].memory == 4096 && one(vsphere_virtual_machine.vm[0].disk).size == 42 && one(vsphere_virtual_machine.vm[0].disk).controller_type == "sata" && one(vsphere_virtual_machine.vm[0].disk).unit_number == 0
    error_message = "cpus, memory and the disk: the release's recommended (disk_file.disk_gib), the OVA's disk on its SATA controller"
  }
  assert {
    condition     = vsphere_virtual_machine.vm[0].guest_id == "other4xLinux64Guest" && vsphere_virtual_machine.vm[0].sata_controller_count == 1 && vsphere_virtual_machine.vm[0].firmware == "efi"
    error_message = "the VM keeps what the OVA declares: its guest type, SATA controller and EFI firmware"
  }
  assert {
    condition     = vsphere_virtual_machine.vm[0].resource_pool_id == "resgroup-9" && vsphere_virtual_machine.vm[0].host_system_id == "host-12" && vsphere_virtual_machine.vm[0].datastore_id == "datastore-14"
    error_message = "the cluster's resource pool, deployed through the given host onto the datastore"
  }
}

run "without_a_cluster_the_hosts_resource_pool" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    cluster = null
  }
  assert {
    condition     = length(data.vsphere_compute_cluster.cluster) == 0 && vsphere_virtual_machine.vm[0].resource_pool_id == "resgroup-13"
    error_message = "a host outside any cluster: its root resource pool"
  }
}

run "roles_name_the_nics_by_their_macs" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    macs         = { lan = "00:50:56:01:02:03" }
  }
  assert {
    condition     = output.macs.lan == "00:50:56:01:02:03" && can(regex("^00:50:56:[0-3][0-9a-f](:[0-9a-f]{2}){2}$", output.macs.uplink))
    error_message = "macs: a given MAC kept, the other derived in vSphere's static range (lower case)"
  }
  assert {
    condition = module.core[0].seed.interfaces == tomap({
      uplink = "mac=${output.macs.uplink}"
      lan    = "static,address=198.51.100.10/24,mac=00:50:56:01:02:03"
    })
    error_message = "the seed names each role by its MAC, the secondary with its static address"
  }
  assert {
    condition     = length(vsphere_virtual_machine.vm[0].network_interface) == 2 && vsphere_virtual_machine.vm[0].network_interface[0].mac_address == output.macs.uplink && vsphere_virtual_machine.vm[0].network_interface[1].mac_address == "00:50:56:01:02:03" && alltrue(vsphere_virtual_machine.vm[0].network_interface[*].use_static_mac)
    error_message = "each NIC with the seed's MAC, static, the primary first"
  }
  assert {
    condition     = toset(keys(data.vsphere_network.nic)) == toset(["VM Network", "lan-pg"])
    error_message = "each NIC's network is looked up"
  }
}

run "a_derived_mac_is_the_same_on_every_plan_and_keyed_by_the_address" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  assert {
    condition     = output.macs.primary == format("00:50:56:%02x:%s:%s", parseint(substr(sha256("192.0.2.10/24/primary"), 0, 2), 16) % 64, substr(sha256("192.0.2.10/24/primary"), 2, 2), substr(sha256("192.0.2.10/24/primary"), 4, 2))
    error_message = "the primary's MAC: 00:50:56, then sha256(address/role)'s first three bytes, the first under 0x40"
  }
  assert {
    condition     = module.core[0].seed.interfaces == null && length(vsphere_virtual_machine.vm[0].network_interface) == 1
    error_message = "a release without roles is given no interfaces, and one NIC"
  }
}

run "under_the_releases_least_size_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    disk_gib = 39
  }
  expect_failures = [vsphere_virtual_machine.vm, check.size]
}

run "at_the_releases_least_size_is_planned_with_a_warning" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    disk_gib = 40
  }
  expect_failures = [check.size]
}

run "memory_under_the_releases_least_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    memory_mib = 2047
  }
  expect_failures = [vsphere_virtual_machine.vm, check.size]
}

run "memory_at_the_releases_least_is_planned_with_a_warning" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    memory_mib = 2048
  }
  assert {
    condition     = vsphere_virtual_machine.vm[0].memory == 2048
    error_message = "memory at the release's min is planned"
  }
  expect_failures = [check.size]
}

# cpus: min 2, recommended 4.
run "cpus_under_the_releases_least_are_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    cpus = 1
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICzc36zJxWVdRkJrpBjULCBDeG4RTNgtmKaq46v67n+"
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      disk             = { vmware = { format = "ova", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 40, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.ova", format = "ova", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 40, disk_gib = 42 }
      size             = { cpus = { min = 2, recommended = 4 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
    }
  }
  expect_failures = [vsphere_virtual_machine.vm, check.size]
}

run "cpus_at_the_releases_least_are_planned_with_a_warning" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    cpus = 2
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICzc36zJxWVdRkJrpBjULCBDeG4RTNgtmKaq46v67n+"
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      disk             = { vmware = { format = "ova", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 40, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.ova", format = "ova", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 40, disk_gib = 42 }
      size             = { cpus = { min = 2, recommended = 4 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
    }
  }
  assert {
    condition     = vsphere_virtual_machine.vm[0].num_cpus == 2
    error_message = "cpus at the release's min is planned"
  }
  expect_failures = [check.size]
}

# The disk's least is os_gib plus the app's min (22 + 30 = 52) when above the OVA's capacity (40).
run "a_disk_under_os_and_app_min_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    disk_gib = 51
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICzc36zJxWVdRkJrpBjULCBDeG4RTNgtmKaq46v67n+"
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      disk             = { vmware = { format = "ova", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 40, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.ova", format = "ova", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 40, disk_gib = 42 }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 30, recommended = 30 } }
    }
  }
  expect_failures = [vsphere_virtual_machine.vm, check.size]
}

run "a_disk_at_os_and_app_min_is_planned" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    disk_gib = 52
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICzc36zJxWVdRkJrpBjULCBDeG4RTNgtmKaq46v67n+"
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      disk             = { vmware = { format = "ova", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 40, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.ova", format = "ova", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 40, disk_gib = 42 }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 30, recommended = 30 } }
    }
  }
  assert {
    condition     = one(vsphere_virtual_machine.vm[0].disk).size == 52
    error_message = "a disk at os_gib plus the app's min is planned"
  }
}

run "a_disk_of_a_fraction_of_a_gib_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    disk_gib = 42.5
  }
  expect_failures = [var.disk_gib]
}

run "a_seed_disk_other_than_an_ova_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICzc36zJxWVdRkJrpBjULCBDeG4RTNgtmKaq46v67n+"
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      disk             = { vmware = { format = "ova", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 40, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.qcow2", format = "qcow2", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 40, disk_gib = 42 }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
    }
  }
  expect_failures = [vsphere_virtual_machine.vm]
}

run "power_off_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    power = "off"
  }
  expect_failures = [var.power]
}

run "power_other_than_on_or_off_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    power = "stopped"
  }
  expect_failures = [var.power]
}

run "extra_nics_without_a_primary_role_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    extra_nics = { lan = { network = "lan-pg" } }
  }
  expect_failures = [var.extra_nics]
}

run "an_extra_nic_with_the_primarys_role_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { uplink = { network = "lan-pg" } }
  }
  expect_failures = [var.extra_nics]
}

run "an_ipv6_extra_nic_address_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "2001:db8::5/64" } }
  }
  expect_failures = [var.extra_nics]
}

run "a_mac_for_an_unknown_role_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    macs = { lan = "00:50:56:01:02:03" }
  }
  expect_failures = [var.macs]
}

run "two_roles_sharing_a_mac_are_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg" } }
    macs         = { uplink = "00:50:56:01:02:03", lan = "00:50:56:01:02:03" }
  }
  expect_failures = [var.macs]
}

run "a_mac_above_vspheres_static_range_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    macs = { primary = "00:50:56:40:00:00" }
  }
  expect_failures = [var.macs]
}

run "a_mac_outside_vmwares_prefix_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    macs = { primary = "02:50:56:01:02:03" }
  }
  expect_failures = [var.macs]
}

run "a_mac_at_the_top_of_vspheres_static_range_is_planned" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    macs = { primary = "00:50:56:3f:ff:ff" }
  }
  assert {
    condition     = output.macs.primary == "00:50:56:3f:ff:ff" && vsphere_virtual_machine.vm[0].network_interface[0].mac_address == "00:50:56:3f:ff:ff"
    error_message = "the top of vSphere's static range is taken"
  }
}

run "a_given_mac_equal_to_another_roles_derived_one_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg" } }
    macs         = { lan = format("00:50:56:%02x:%s:%s", parseint(substr(sha256("192.0.2.10/24/uplink"), 0, 2), 16) % 64, substr(sha256("192.0.2.10/24/uplink"), 2, 2), substr(sha256("192.0.2.10/24/uplink"), 4, 2)) }
  }
  expect_failures = [vsphere_virtual_machine.vm]
}

run "an_upper_case_mac_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    macs = { primary = "00:50:56:0A:0B:0C" }
  }
  expect_failures = [var.macs]
}

run "an_empty_primary_role_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = ""
  }
  expect_failures = [var.primary_role]
}

run "a_name_with_an_underscore_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    name = "demo_1"
  }
  expect_failures = [var.name]
}

run "an_address_without_its_prefix_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    address = "192.0.2.10"
  }
  expect_failures = [var.address]
}

# ---------------------------------------------------------------- one box, from reserved on

# The box's runs share one state, a release with two NIC roles: uplink (the primary) and lan.

run "reserved" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
  variables {
    make         = false
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
  }
  assert {
    condition     = length(module.core) == 0 && length(vsphere_virtual_machine.vm) == 0 && length(vsphere_file.seed) == 0 && length(terraform_data.seed) == 0 && length(data.vsphere_datacenter.dc) == 0 && length(data.vsphere_network.nic) == 0
    error_message = "reserved: no seed, ISO, VM or install, and nothing read from vCenter"
  }
  assert {
    condition     = output.box.made == false && output.box.address == "192.0.2.10" && output.box.server == null && length(output.box.remake) == 0 && output.box.names == tolist(["console.demo.example.net"])
    error_message = "reserved: made false, its address and names, nothing to power or remake"
  }
  assert {
    condition     = sort(keys(output.box)) == sort(["made", "address", "user", "host_key_line", "short_name", "version", "names", "ctl_path", "server", "remake"])
    error_message = "box: the contract's ten keys, reserved too"
  }
  assert {
    condition     = output.project == null
    error_message = "reserved: no project (no seed)"
  }
}

run "made" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
  }
  assert {
    condition     = output.box.made && output.box.address == "192.0.2.10" && output.box.short_name == "ex" && output.box.ctl_path == "tests/fixtures/fake-stow"
    error_message = "made: at the given address"
  }
  assert {
    condition     = output.project == "example"
    error_message = "project: the seed's name"
  }
  assert {
    condition     = output.box.server == "module.app.vsphere_virtual_machine.vm[0]"
    error_message = "box.server: the VM, under self_address"
  }
  assert {
    condition = toset(output.box.remake) == toset([
      "module.app.vsphere_virtual_machine.vm[0]",
      "module.app.terraform_data.seed[0]",
      "module.app.vsphere_file.seed[0]",
      "module.app.terraform_data.seed_uploaded[0]",
      "terraform_data.created",
      "module.app.module.core[0].stowage_vm_install.vm",
      "module.app.module.core[0].stowage_vm_seed.vm",
      "module.app.module.core[0].terraform_data.disk_dir[0]",
    ])
    error_message = "box.remake: the VM, the seed ISO's build, upload and local removal, the root's gate, the core's install, seed and disk directory"
  }
  assert {
    condition     = !anytrue([for a in output.box.remake : strcontains(a, "nics_made")])
    error_message = "box.remake never holds the NICs' record: a restore keeps the networks and MACs"
  }
  assert {
    condition     = module.core[0].seed.meta_data == "instance-id: demo1\n" && vsphere_file.seed[0].destination_file == "stowage/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso" && vsphere_file.seed[0].datastore == "ds1" && vsphere_file.seed[0].datacenter == "dc1"
    error_message = "the seed ISO: on the datastore under stowage/, named by the seed's id"
  }
  assert {
    condition     = one(vsphere_virtual_machine.vm[0].cdrom).path == vsphere_file.seed[0].destination_file && one(vsphere_virtual_machine.vm[0].cdrom).datastore_id == "datastore-14"
    error_message = "the CD-ROM is the seed ISO on the datastore"
  }
  assert {
    condition     = vsphere_file.seed[0].source_file == abspath(".terraform/test-seed-dir/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso") && terraform_data.seed[0].output == ".terraform/test-seed-dir/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso"
    error_message = "the ISO is built in seed_dir (recorded as given), and uploaded from there"
  }
  assert {
    condition     = !fileexists(terraform_data.seed[0].output)
    error_message = "the local ISO is removed once uploaded"
  }
  assert {
    condition     = output.install_power == "on" && module.core[0].seed.network.address == "192.0.2.10/24" && module.core[0].seed.network.gateway == "192.0.2.1"
    error_message = "made: the install records on, the seed's addressing static"
  }
  assert {
    condition     = jsonencode(terraform_data.nics_made[0].output) == jsonencode({ networks = { lan = "lan-pg", uplink = "VM Network" }, macs = output.macs })
    error_message = "the NICs' networks and MACs recorded at the creation"
  }
  assert {
    condition     = [for n in vsphere_virtual_machine.vm[0].network_interface : n.mac_address] == [output.macs.uplink, output.macs.lan]
    error_message = "the VM's NICs: the primary's, then lan's, each with its MAC"
  }
}

# A restore: `-replace` of every address of box.remake (the root's gate aside: none here) with the
# box's export.
run "restored" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
  plan_options {
    replace = [
      vsphere_virtual_machine.vm[0],
      terraform_data.seed[0],
      vsphere_file.seed[0],
      terraform_data.seed_uploaded[0],
      module.core[0].stowage_vm_install.vm,
      module.core[0].stowage_vm_seed.vm,
      module.core[0].terraform_data.disk_dir[0],
    ]
  }
  variables {
    primary_role    = "uplink"
    extra_nics      = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    restore_pending = true
    secrets_export  = "export: true\nproject: ex\n"
  }
  assert {
    condition     = output.box.address == "192.0.2.10" && output.macs.uplink == format("00:50:56:%02x:%s:%s", parseint(substr(sha256("192.0.2.10/24/uplink"), 0, 2), 16) % 64, substr(sha256("192.0.2.10/24/uplink"), 2, 2), substr(sha256("192.0.2.10/24/uplink"), 4, 2))
    error_message = "a restore keeps the address and the MACs"
  }
  assert {
    condition     = !fileexists(terraform_data.seed[0].output) && one(vsphere_virtual_machine.vm[0].cdrom).path == vsphere_file.seed[0].destination_file
    error_message = "a restore's new ISO is uploaded, on the CD-ROM, and removed here"
  }
  assert {
    condition     = output.install_power == "on"
    error_message = "a restore: the install records on"
  }
}

# The ISO rebuilt from the same seed (`-replace` of its build): uploaded to the same file, whose id
# does not change, and removed from this machine again.
run "a_rebuilt_iso_is_removed_once_uploaded" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
  plan_options {
    replace = [terraform_data.seed[0]]
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
  }
  assert {
    condition     = vsphere_file.seed[0].id == "[ds1] dc1/stowage/seed.iso" && !fileexists(terraform_data.seed[0].output)
    error_message = "a rebuild's ISO is removed once uploaded, the upload's id unchanged"
  }
}

# Another seed_dir (another operator's) changes nothing made: the ISO is not built or uploaded
# again, and the upload keeps the path it was made from.
run "a_new_seed_dir_changes_nothing_made" {
  command = apply
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    seed_dir     = ".terraform/test-seed-dir-2"
  }
  assert {
    condition     = terraform_data.seed[0].output == ".terraform/test-seed-dir/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso" && vsphere_file.seed[0].source_file == abspath(".terraform/test-seed-dir/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso") && terraform_data.seed_uploaded[0].output == ".terraform/test-seed-dir/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso"
    error_message = "a new seed_dir neither moves the build's path nor builds or uploads the ISO again"
  }
}

# The seed is made once: what it configures, changed after it, is refused. A change of the NICs'
# roles, networks or MACs is refused by their record, before the VM is planned.
run "a_nic_role_removed_after_the_create_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
  }
  expect_failures = [terraform_data.nics_made]
}

run "an_address_not_in_the_seed_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    address      = "192.0.2.11/24"
    macs         = run.a_new_seed_dir_changes_nothing_made.macs
  }
  expect_failures = [vsphere_virtual_machine.vm]
}

run "a_gateway_not_in_the_seed_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    gateway      = "192.0.2.254"
  }
  expect_failures = [vsphere_virtual_machine.vm]
}

run "a_secondary_address_not_in_the_seed_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.11/24" } }
  }
  expect_failures = [vsphere_virtual_machine.vm]
}

run "a_hostname_not_in_the_seed_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    hostname     = "other"
  }
  expect_failures = [vsphere_virtual_machine.vm]
}

run "a_network_changed_after_the_create_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "other-pg", address = "198.51.100.10/24" } }
  }
  expect_failures = [terraform_data.nics_made]
}

run "a_mac_changed_after_the_create_is_refused" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
    macs         = { lan = "00:50:56:01:02:03" }
  }
  expect_failures = [terraform_data.nics_made]
}

run "the_same_box_plans_clean" {
  command = plan
  module {
    source = "./modules/vsphere"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { network = "lan-pg", address = "198.51.100.10/24" } }
  }
  assert {
    condition     = output.box.made && output.install_power == "on"
    error_message = "the box as made plans without a refusal"
  }
}
