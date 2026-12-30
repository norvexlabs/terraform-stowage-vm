# modules/truenas, offline: mocked truenas and stowage providers. The `vm truenas` steps
# run for real, with tests/fixtures/fake-stow as the release's installer (the seed's ctl_path),
# which refuses a step not given the environment Stowage's step reads. The plan runs on an empty
# state come first; then the runs share one state, in order: reserved, made (with power off: the
# first boot starts it), powered off, on again, restored, a changed NIC refused.
#
# Mocked providers give a resource the same values whenever it is made, so these runs cannot tell
# a replacement from an update: that power changes truenas_vm_power and the install's power alone
# (provider 0.13.0), and that a -replace over remake keeps the address, are proved live; a restore
# is not yet.

mock_provider "truenas" {
  mock_resource "truenas_vm" {
    defaults = { id = 7 }
  }
  mock_resource "truenas_dataset" {
    defaults = {
      id         = "tank/vms/demo1-staging"
      mountpoint = "/mnt/tank/vms/demo1-staging"
    }
  }
  mock_resource "truenas_zvol" {
    defaults = { id = "tank/vms/demo1" }
  }
  mock_resource "truenas_vm_power" {
    defaults = { id = "7" }
  }
}

mock_provider "stowage" {
  mock_resource "stowage_vm_seed" {
    defaults = {
      name             = "example"
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      ctl_path         = "tests/fixtures/fake-stow"
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      app_gib          = 20
      disk             = { truenas = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = null, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.qcow2", format = "qcow2", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = null, disk_gib = 42 }
      size = {
        cpus       = { min = 2, recommended = 2 }
        memory_mib = { min = 2048, recommended = 4096 }
        app_gib    = { min = 10, recommended = 20 }
      }
      firewall = { ssh_sources = ["203.0.113.0/24"], open_ports = [] }
      # The release's roles: two NICs of no LAN, two ports of the LAN home and one of the LAN guest.
      # Each run gives the roles it is about.
      nics = {
        uplink = { mac = null, attach = null, bridge = null, primary = true }
        edge   = { mac = null, attach = null, bridge = null, primary = false }
        port1  = { mac = null, attach = null, bridge = "home", primary = false }
        port2  = { mac = null, attach = null, bridge = "home", primary = false }
        guest1 = { mac = null, attach = null, bridge = "guest", primary = false }
      }
    }
  }
}

variables {
  self_address   = "module.app"
  name           = "demo1"
  pool           = "tank"
  parent_dataset = "vms"
  address        = "192.0.2.10/24"
  gateway        = "192.0.2.1"
  dns            = ["192.0.2.1"]
  attach         = "br0"
  disk_dir       = ".terraform/test-disk-dir"
  installer      = "registry.example.net/ex/ex-installer@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  ssh_key_file   = "tests/fixtures/id_test"
  ssh_sources    = ["203.0.113.0/24"]
  domains        = { console = "console.demo.example.net" }
  remake_extra   = ["terraform_data.created"]
}

# ---------------------------------------------------------------- plans on an empty state

run "roles_name_the_nics_by_their_macs" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { attach = "br1", address = "198.51.100.10/24" } }
    macs         = { lan = "02:aa:bb:cc:dd:ee" }
  }
  assert {
    condition     = output.macs.lan == "02:aa:bb:cc:dd:ee" && can(regex("^02(:[0-9a-f]{2}){5}$", output.macs.uplink)) && output.macs.uplink == lower(output.macs.uplink)
    error_message = "macs: a given MAC kept, the other derived (locally administered, lower case)"
  }
  assert {
    condition = module.core[0].seed.interfaces == tomap({
      uplink = "mac=${output.macs.uplink}"
      lan    = "static,address=198.51.100.10/24,mac=02:aa:bb:cc:dd:ee"
    })
    error_message = "the seed names each role by its MAC, the secondary with its static address"
  }
  assert {
    condition     = jsondecode(truenas_vm_device.nic["uplink"].attributes).nic_attach == "br0" && jsondecode(truenas_vm_device.nic["lan"].attributes).nic_attach == "br1" && jsondecode(truenas_vm_device.nic["uplink"].attributes).mac == output.macs.uplink
    error_message = "each NIC on its bridge with the seed's MAC"
  }
  assert {
    condition     = truenas_vm_device.nic["uplink"].order < truenas_vm_device.nic["lan"].order
    error_message = "the primary NIC first"
  }
}

run "a_derived_mac_is_the_same_on_every_plan_and_keyed_by_the_address" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  assert {
    condition     = output.macs.primary == join(":", concat(["02"], regexall("..", substr(sha256("192.0.2.10/24/primary"), 0, 10))))
    error_message = "the primary's MAC: 02 then sha256(address/role)'s first five bytes"
  }
  assert {
    condition     = module.core[0].seed.interfaces == null
    error_message = "a release without roles is given no interfaces"
  }
}

run "the_size_defaults_to_the_releases_recommended" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  assert {
    condition     = truenas_vm.vm[0].cores == 2 && truenas_vm.vm[0].memory == 4096 && truenas_zvol.disk[0].volsize == 42 * 1073741824
    error_message = "cpus, memory and the disk: the release's recommended (disk_file.disk_gib)"
  }
  assert {
    condition     = truenas_zvol.disk[0].name == "tank/vms/demo1" && truenas_dataset.staging[0].name == "tank/vms/demo1-staging"
    error_message = "the zvol and the staging dataset under pool/parent_dataset, named lower-case"
  }
}

run "under_the_releases_least_size_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    disk_gib = 31
  }
  expect_failures = [truenas_zvol.disk, check.size]
}

run "at_the_releases_least_size_is_planned_with_a_warning" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    disk_gib = 32
  }
  expect_failures = [check.size]
}

run "extra_nics_without_a_primary_role_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    extra_nics = { lan = { attach = "br1" } }
  }
  expect_failures = [var.extra_nics]
}

run "a_mac_for_an_unknown_role_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    macs = { lan = "02:aa:bb:cc:dd:ee" }
  }
  expect_failures = [var.macs]
}

run "two_roles_sharing_a_mac_are_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { attach = "br1" } }
    macs         = { uplink = "02:aa:bb:cc:dd:ee", lan = "02:aa:bb:cc:dd:ee" }
  }
  expect_failures = [var.macs]
}

run "an_ipv6_extra_nic_address_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { lan = { attach = "br1", address = "2001:db8::5/64" } }
  }
  expect_failures = [var.extra_nics]
}

run "an_extra_nic_with_the_primarys_role_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics   = { uplink = { attach = "br1" } }
  }
  expect_failures = [var.extra_nics]
}

# A port of the VM's LAN (the seed's nics[role].bridge) on another NIC's network would have the VM
# lease addresses there. The seed names the LANs, so the refusal comes once it is made.
run "a_lan_port_on_the_primarys_network_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics = {
      port1 = { attach = "br0" }
    }
  }
  expect_failures = [terraform_data.nics_made, truenas_zvol.disk]
}

run "a_lan_port_on_another_lans_network_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics = {
      port1  = { attach = "br5" }
      guest1 = { attach = "br5" }
    }
  }
  expect_failures = [terraform_data.nics_made, truenas_zvol.disk]
}

run "lan_ports_on_networks_of_their_own_are_planned" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics = {
      port1 = { attach = "br5" }
      port2 = { attach = "br6" }
    }
  }
  assert {
    condition     = length(truenas_vm_device.nic) == 3
    error_message = "ports on networks of their own: planned"
  }
}

run "nics_of_no_lan_may_share_a_network" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
    extra_nics = {
      edge  = { attach = "br0" }
      port1 = { attach = "br5" }
    }
  }
  assert {
    condition     = length(truenas_vm_device.nic) == 3
    error_message = "two NICs of no LAN on one network: planned"
  }
}

run "a_seed_without_an_installer_for_this_machine_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      ctl_path         = null
      user_data        = "#cloud-config\n"
      meta_data        = "instance-id: demo1\n"
      disk             = { truenas = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = null, disk_gib = 42, cloud_image = null } }
      disk_file        = { path = "/d/ex.qcow2", format = "qcow2", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = null, disk_gib = 42 }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
    }
  }
  expect_failures = [terraform_data.image]
}

run "an_empty_primary_role_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = ""
  }
  expect_failures = [var.primary_role]
}

run "an_upper_case_mac_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    macs = { primary = "02:AA:BB:CC:DD:EE" }
  }
  expect_failures = [var.macs]
}

run "a_dashed_name_names_the_vm_without_its_dashes" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    name = "Demo-1"
  }
  assert {
    condition     = truenas_vm.vm[0].name == "Demo1" && truenas_zvol.disk[0].name == "tank/vms/demo1" && truenas_dataset.staging[0].name == "tank/vms/demo1-staging" && module.core[0].seed.hostname == "demo-1"
    error_message = "a dashed name: the VM, its zvol and its staging dataset without dashes (lower-cased for the storage); the hostname keeps them"
  }
}

run "a_name_of_one_character_is_planned" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    name = "a"
  }
  assert {
    condition     = truenas_vm.vm[0].name == "a"
    error_message = "a name of one character"
  }
}

run "a_name_starting_with_a_dash_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    name = "-a"
  }
  expect_failures = [var.name]
}

run "a_name_ending_with_a_dash_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    name = "demo-"
  }
  expect_failures = [var.name]
}

run "a_name_over_50_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    name = "a-${join("", [for i in range(48) : "b"])}c"
  }
  expect_failures = [var.name]
}

run "a_name_of_50_is_planned" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    name = "a-${join("", [for i in range(48) : "b"])}"
  }
  assert {
    condition     = length(truenas_vm.vm[0].name) == 49
    error_message = "a name of 50 with one dash: a VM name of 49"
  }
}

run "an_address_without_its_prefix_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    address = "192.0.2.10"
  }
  expect_failures = [var.address]
}

run "power_other_than_on_or_off_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    power = "stopped"
  }
  expect_failures = [var.power]
}

# ---------------------------------------------------------------- one box, from reserved on

run "reserved" {
  command = apply
  module {
    source = "./modules/truenas"
  }
  variables {
    make = false
  }
  assert {
    condition     = length(module.core) == 0 && length(truenas_vm.vm) == 0 && length(truenas_zvol.disk) == 0 && length(truenas_dataset.staging) == 0 && length(terraform_data.seed) == 0
    error_message = "reserved: no seed, storage, VM or install"
  }
  assert {
    condition     = output.box.made == false && output.box.address == "192.0.2.10" && output.box.server == null && length(output.box.remake) == 0 && output.box.names == tolist(["console.demo.example.net"])
    error_message = "reserved: made false, its address and names, nothing to power or remake"
  }
  assert {
    condition     = output.project == null
    error_message = "reserved: no project (no seed)"
  }
  assert {
    condition     = sort(keys(output.box)) == sort(["made", "address", "user", "host_key_line", "short_name", "version", "names", "ctl_path", "server", "remake"])
    error_message = "box: the contract's ten keys, reserved too"
  }
}

# Made with power off: the first boot starts it anyway, so the install runs.
run "made" {
  command = apply
  module {
    source = "./modules/truenas"
  }
  variables {
    power = "off"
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
    condition     = output.box.server == "module.app.truenas_vm_power.vm[0]"
    error_message = "box.server: the VM's power, under self_address"
  }
  assert {
    condition = toset(output.box.remake) == toset([
      "module.app.truenas_vm_power.vm[0]",
      "module.app.terraform_data.first_boot[0]",
      "module.app.truenas_zvol.disk[0]",
      "module.app.terraform_data.image[0]",
      "module.app.terraform_data.seed[0]",
      "module.app.truenas_vm.vm[0]",
      "module.app.truenas_vm_device.disk[0]",
      "module.app.truenas_vm_device.seed[0]",
      "module.app.stowage_truenas_vm_stop.vm[0]",
      "module.app.truenas_vm_device.nic[\"primary\"]",
      "terraform_data.created",
      "module.app.module.core[0].stowage_vm_install.vm",
      "module.app.module.core[0].stowage_vm_seed.vm",
      "module.app.module.core[0].terraform_data.disk_dir[0]",
    ])
    error_message = "box.remake: everything made for the VM but the staging dataset, the root's gate, the core's install, seed and disk directory"
  }
  assert {
    condition     = !anytrue([for a in output.box.remake : strcontains(a, "truenas_dataset")])
    error_message = "box.remake never holds the staging dataset"
  }
  assert {
    condition     = truenas_vm_power.vm[0].running
    error_message = "a VM made with power off is started for its first install"
  }
  assert {
    condition     = module.core[0].seed.meta_data == "instance-id: demo1\n" && terraform_data.seed[0].output == "/mnt/tank/vms/demo1-staging/seed-${substr(sha256(module.core[0].seed.id), 0, 16)}.iso"
    error_message = "the seed ISO: on the staging dataset, named by the seed's id"
  }
  assert {
    condition     = jsondecode(truenas_vm_device.seed[0].attributes).path == terraform_data.seed[0].output && jsondecode(truenas_vm_device.disk[0].attributes).path == "/dev/zvol/tank/vms/demo1"
    error_message = "the CD-ROM is the seed ISO, the disk the zvol"
  }
  assert {
    condition     = stowage_truenas_vm_stop.vm[0].vm_id == 7
    error_message = "the stop holds the VM's id, for the destroy"
  }
  assert {
    condition     = output.install_power == "on"
    error_message = "made with power off: the install records on, its first boot running"
  }
}

run "a_second_after_the_create" {
  command = apply
  module {
    source = "./tests/wait"
  }
}

# Power, as stowage-deploy plans it (-refresh=false).
run "powered_off" {
  command = apply
  module {
    source = "./modules/truenas"
  }
  plan_options {
    refresh = false
  }
  variables {
    power = "off"
  }
  assert {
    condition     = !truenas_vm_power.vm[0].running && truenas_vm.vm[0].autostart
    error_message = "power off stops the VM, autostart unchanged"
  }
  assert {
    condition     = output.box.made && output.box.server == "module.app.truenas_vm_power.vm[0]" && length(output.box.remake) == 14
    error_message = "power off leaves the box as it was"
  }
  assert {
    condition     = output.install_power == "off"
    error_message = "powered off: the install records off"
  }
}

run "powered_on" {
  command = apply
  module {
    source = "./modules/truenas"
  }
  plan_options {
    refresh = false
  }
  assert {
    condition     = truenas_vm_power.vm[0].running
    error_message = "power on starts the VM again"
  }
  assert {
    condition     = output.install_power == "on"
    error_message = "powered on: the install records on"
  }
}

# A restore of a box powered off: `-replace` of every address of box.remake (the root's gate aside:
# none here) with the box's export. The new first boot starts the VM for the install.
run "restored" {
  command = apply
  module {
    source = "./modules/truenas"
  }
  plan_options {
    replace = [
      truenas_vm_power.vm[0],
      terraform_data.first_boot[0],
      truenas_zvol.disk[0],
      terraform_data.image[0],
      terraform_data.seed[0],
      truenas_vm.vm[0],
      truenas_vm_device.disk[0],
      truenas_vm_device.seed[0],
      stowage_truenas_vm_stop.vm[0],
      truenas_vm_device.nic["primary"],
      module.core[0].stowage_vm_install.vm,
      module.core[0].stowage_vm_seed.vm,
      module.core[0].terraform_data.disk_dir[0],
    ]
  }
  variables {
    power           = "off"
    restore_pending = true
    secrets_export  = "export: true\nproject: ex\n"
  }
  assert {
    condition     = output.box.address == "192.0.2.10" && output.macs.primary == join(":", concat(["02"], regexall("..", substr(sha256("192.0.2.10/24/primary"), 0, 10))))
    error_message = "a restore keeps the address and the MAC"
  }
  assert {
    condition     = truenas_vm_power.vm[0].running
    error_message = "a restore's first boot starts the VM, power off or not"
  }
  assert {
    condition     = output.install_power == "on"
    error_message = "a restore while off: the install records on, its first boot running"
  }
}

run "a_second_after_the_restore" {
  command = apply
  module {
    source = "./tests/wait"
  }
}

# The apply that ends a restore of a box powered off: its first boot over, the server stops and
# the install records off, in place.
run "the_end_of_a_restore_while_off" {
  command = apply
  module {
    source = "./modules/truenas"
  }
  plan_options {
    refresh = false
  }
  variables {
    power = "off"
  }
  assert {
    condition     = !truenas_vm_power.vm[0].running
    error_message = "the end of a restore while off stops the server"
  }
  assert {
    condition     = output.install_power == "off"
    error_message = "the end of a restore while off: the install records off"
  }
}

# The seed is made once: a NIC added after it is not in the seed, and refused.
run "a_nic_not_in_the_seed_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    primary_role = "uplink"
  }
  expect_failures = [truenas_zvol.disk, terraform_data.nics_made]
}

run "an_address_not_in_the_seed_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    address = "192.0.2.11/24"
  }
  expect_failures = [truenas_zvol.disk, terraform_data.nics_made]
}

run "a_bridge_changed_after_the_create_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    attach = "br9"
  }
  expect_failures = [terraform_data.nics_made]
}

run "a_mac_changed_after_the_create_is_refused" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    macs = { primary = "02:aa:bb:cc:dd:ee" }
  }
  expect_failures = [terraform_data.nics_made]
}

# The seed is made once: a later installer leaves it, its ctl_path and the disk's step as the
# creating release made them.
run "a_later_installer_leaves_the_seed_and_the_steps" {
  command = plan
  module {
    source = "./modules/truenas"
  }
  variables {
    installer = "registry.example.net/ex/ex-installer@sha256:2222222222222222222222222222222222222222222222222222222222222222"
  }
  assert {
    condition     = strcontains(module.core[0].seed.installer, "1111111111111111111111111111111111111111111111111111111111111111") && module.core[0].seed.ctl_path == "tests/fixtures/fake-stow"
    error_message = "a later installer changes the seed or its ctl_path"
  }
}
