# modules/scaleway, offline: mocked scaleway and stowage providers. The plan runs on an empty
# state come first; then the runs share one state, in order: reserved, made (with power off: the
# first boot starts it), powered off, on again, restored, an existing box's plans, a resize.
#
# Mocked providers give a resource the same values whenever it is made, so these runs cannot tell
# a replacement from an update: that power changes the server and the install's power alone is
# the module's design (local.running gives both), not yet proved live on Scaleway.

# Scaleway checks zoned ids where one resource names another: those are given as such.
mock_provider "scaleway" {
  mock_resource "scaleway_instance_ip" {
    defaults = {
      id      = "fr-par-1/11111111-1111-1111-1111-111111111111"
      address = "198.51.100.10"
    }
  }
  mock_resource "scaleway_block_snapshot" {
    defaults = { id = "fr-par-1/22222222-2222-2222-2222-222222222222" }
  }
  mock_resource "scaleway_instance_image" {
    defaults = { id = "fr-par-1/33333333-3333-3333-3333-333333333333" }
  }
  mock_resource "scaleway_instance_security_group" {
    defaults = { id = "fr-par-1/55555555-5555-5555-5555-555555555555" }
  }
  mock_data "scaleway_instance_image" {
    defaults = { id = "fr-par-1/77777777-7777-7777-7777-777777777777" }
  }
  mock_data "scaleway_instance_server_type" {
    defaults = {
      cpu            = 2
      ram            = 4294967296
      availability   = "available"
      end_of_service = false
    }
  }

  # The IPv6 prefix its own id and prefix (both IPs are of one type, which the mock's defaults
  # cannot tell apart), so a swap of the two shows.
  override_resource {
    target = scaleway_instance_ip.v6[0]
    values = {
      id      = "fr-par-1/66666666-6666-6666-6666-666666666666"
      address = null
      prefix  = "2001:db8:1:2::/64"
    }
  }
}

mock_provider "stowage" {
  mock_resource "stowage_vm_seed" {
    defaults = {
      name             = "example"
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      ctl_path         = "/home/op/.cache/terraform-provider-stowage/installers/1111111111111111111111111111111111111111111111111111111111111111/linux-amd64/ex-stow"
      user_data        = "#cloud-config\n"
      app_gib          = 20
      disk             = { scaleway = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = null, disk_gib = 42, cloud_image = "ex-2026-12-1" } }
      disk_file        = { path = "/d/ex.qcow2", format = "qcow2", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = null, disk_gib = 42 }
      size = {
        cpus       = { min = 2, recommended = 2 }
        memory_mib = { min = 2048, recommended = 4096 }
        app_gib    = { min = 10, recommended = 20 }
      }
      firewall = {
        ssh_sources = ["203.0.113.0/24"]
        open_ports = [
          { protocol = "tcp", port = 443, sources = ["0.0.0.0/0"] },
          { protocol = "tcp", port = 443, sources = ["::/0"] },
          { protocol = "udp", port = 51820, sources = ["0.0.0.0/0", "::/0"] },
        ]
      }
    }
  }
}

variables {
  self_address  = "module.app"
  name          = "demo"
  zone          = "fr-par-1"
  instance_type = "PLAY2-MICRO"
  bucket        = "stowage-disks"
  disk_dir      = ".terraform/test-disk-dir"
  installer     = "registry.example.net/ex/ex-installer@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  ssh_key_file  = "tests/fixtures/id_test"
  ssh_sources   = ["203.0.113.0/24"]
  domains       = { console = "console.demo.example.net" }
  remake_extra  = ["terraform_data.created"]
  tags          = ["demo"]
}

# ---------------------------------------------------------------- plans on an empty state

run "an_overlay_box_has_the_stacks_ipv6_alone" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    ipv6       = false
    stack_ipv6 = true
  }
  assert {
    condition     = length(scaleway_instance_ip.v6) == 0
    error_message = "ipv6 false, stack_ipv6 true: no IPv6 prefix reserved (the core's test proves the seed takes stack_ipv6)"
  }
}

run "a_given_image_registers_nothing" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    image_id = "fr-par-1/44444444-4444-4444-4444-444444444444"
  }
  assert {
    condition     = length(scaleway_instance_image.disk) == 0 && length(scaleway_object.disk) == 0 && length(scaleway_block_snapshot.disk) == 0 && length(data.scaleway_instance_image.release) == 0 && scaleway_instance_server.vm[0].image == "fr-par-1/44444444-4444-4444-4444-444444444444"
    error_message = "with image_id: that image, nothing uploaded, registered or looked up"
  }
  assert {
    condition     = !anytrue([for a in output.box.remake : strcontains(a, "scaleway_instance_image") || strcontains(a, "disk_dir")])
    error_message = "with image_id: no image or disk directory to remake"
  }
}

run "the_disk_is_never_under_the_seeds_disk_gib" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  override_resource {
    target = module.core[0].stowage_vm_seed.vm
    values = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      user_data        = "#cloud-config\n"
      app_gib          = 20
      disk             = { scaleway = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = 60, disk_gib = 60, cloud_image = null } }
      disk_file        = { path = "/d/ex.qcow2", format = "qcow2", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = 60, disk_gib = 60 }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
      firewall         = { ssh_sources = ["203.0.113.0/24"], open_ports = [] }
    }
  }
  assert {
    condition     = scaleway_instance_server.vm[0].root_volume[0].size_in_gb == 65
    error_message = "the disk: the seed's disk_gib (60 GiB = 65 GB, its image's size) over os_gib + app_gib (42 GiB)"
  }
}

run "the_registered_image_and_its_upload_are_tagged" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  assert {
    condition     = scaleway_object.disk[0].tags == tomap({ demo = "true" }) && scaleway_block_snapshot.disk[0].tags == tolist(["demo"]) && scaleway_instance_image.disk[0].tags == tolist(["demo"])
    error_message = "tags: on the upload (a map, each tag valued: S3 refuses an empty value), the snapshot and the image"
  }
  assert {
    condition     = scaleway_instance_ip.v4.tags == tolist(["demo"]) && scaleway_instance_security_group.vm[0].tags == tolist(["demo"]) && scaleway_instance_server.vm[0].tags == tolist(["demo"])
    error_message = "tags: on the IP, the security group and the server"
  }
}

run "a_tag_object_storage_refuses_is_refused_at_plan" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    tags = ["a#b"]
  }
  expect_failures = [scaleway_object.disk]
}

run "a_tag_of_129_characters_is_refused_at_plan" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    tags = [join("", [for i in range(129) : "a"])]
  }
  expect_failures = [scaleway_object.disk]
}

# Ten distinct tags (one given twice) and one of 128 characters: the limits' accepted side, each
# tag sent once.
run "ten_tags_a_repeat_and_128_characters_are_planned" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    tags = ["t1", "t2", "t3", "t4", "t5", "t6", "t7", "t8", "t9", join("", [for i in range(128) : "a"]), "t1"]
  }
  assert {
    condition     = length(scaleway_object.disk[0].tags) == 10 && scaleway_object.disk[0].tags["t1"] == "true" && length(scaleway_block_snapshot.disk[0].tags) == 10 && length(scaleway_instance_image.disk[0].tags) == 10 && length(scaleway_instance_ip.v4.tags) == 10 && length(scaleway_instance_security_group.vm[0].tags) == 10 && length(scaleway_instance_server.vm[0].tags) == 10
    error_message = "ten distinct tags, one repeated, one of 128 characters: planned, each tag once on every resource"
  }
}

run "eleven_tags_are_refused_at_plan" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    tags = ["t1", "t2", "t3", "t4", "t5", "t6", "t7", "t8", "t9", "t10", "t11"]
  }
  expect_failures = [scaleway_object.disk]
}

# Scaleway's provider reads [] back as null (an inconsistent result after apply): the module sends
# null for no tags. A mocked plan: what the real provider then does is the module's live proof.
run "no_tags_are_null_never_an_empty_list" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    tags = []
  }
  assert {
    condition = alltrue([
      scaleway_object.disk[0].tags == null,
      scaleway_block_snapshot.disk[0].tags == null,
      scaleway_instance_image.disk[0].tags == null,
      scaleway_instance_ip.v4.tags == null,
      scaleway_instance_security_group.vm[0].tags == null,
      scaleway_instance_server.vm[0].tags == null,
    ])
    error_message = "tags = []: every resource's tags null, never an empty list or map"
  }
}

run "port_sources_narrow_close_and_open" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    port_sources = { "tcp/443" = ["198.51.100.0/24"], "udp/51820" = [], "tcp/8443" = ["192.0.2.0/24"] }
  }
  assert {
    condition = [for r in scaleway_instance_security_group.vm[0].inbound_rule : "${r.protocol}/${r.port} ${r.ip_range}"] == [
      "TCP/22 203.0.113.0/24", "TCP/443 198.51.100.0/24", "TCP/8443 192.0.2.0/24",
    ]
    error_message = "port_sources: 443 narrowed, 51820 closed, 8443 opened"
  }
}

run "a_port_with_a_leading_zero_is_refused" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    port_sources = { "tcp/0443" = [] }
  }
  expect_failures = [var.port_sources]
}

run "ssh_sources_null_is_refused" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    ssh_sources = null
  }
  expect_failures = [var.ssh_sources]
}

run "power_other_than_on_or_off_is_refused" {
  command = plan
  module {
    source = "./modules/scaleway"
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
    source = "./modules/scaleway"
  }
  variables {
    make = false
  }
  assert {
    condition     = length(module.core) == 0 && length(scaleway_instance_server.vm) == 0 && length(scaleway_instance_image.disk) == 0 && length(scaleway_instance_security_group.vm) == 0 && length(data.scaleway_instance_server_type.vm) == 0
    error_message = "reserved: no seed, install, image, firewall, server or lookup"
  }
  assert {
    condition     = output.box.made == false && output.box.address == "198.51.100.10" && output.box.server == null && length(output.box.remake) == 0 && output.box.names == tolist(["console.demo.example.net"])
    error_message = "reserved: made false, its address and names, nothing to power or remake"
  }
  assert {
    condition     = sort(keys(output.box)) == sort(["made", "address", "user", "host_key_line", "short_name", "version", "names", "ctl_path", "server", "remake"])
    error_message = "box: the contract's ten keys, reserved too"
  }
  assert {
    condition     = output.address6 == "2001:db8:1:2::/64"
    error_message = "the IPv6 prefix is reserved with the IPv4 address"
  }
  assert {
    condition     = output.project == null
    error_message = "reserved: no project (no seed)"
  }
}

# Made with power off: the first boot starts it anyway, so the install runs.
run "made" {
  command = apply
  module {
    source = "./modules/scaleway"
  }
  variables {
    power = "off"
  }
  assert {
    condition     = output.box.made && output.box.address == "198.51.100.10" && output.box.short_name == "ex" && output.box.ctl_path != null
    error_message = "made: at the reserved address"
  }
  assert {
    condition     = output.project == "example"
    error_message = "project: the seed's name"
  }
  assert {
    condition     = output.box.server == "module.app.scaleway_instance_server.vm[0]"
    error_message = "box.server: the server, under self_address"
  }
  assert {
    condition = toset(output.box.remake) == toset([
      "module.app.scaleway_instance_server.vm[0]",
      "module.app.terraform_data.first_boot[0]",
      "module.app.scaleway_object.disk[0]",
      "module.app.scaleway_block_snapshot.disk[0]",
      "module.app.scaleway_instance_image.disk[0]",
      "terraform_data.created",
      "module.app.module.core[0].stowage_vm_install.vm",
      "module.app.module.core[0].stowage_vm_seed.vm",
      "module.app.module.core[0].terraform_data.disk_dir[0]",
    ])
    error_message = "box.remake: server and its first boot, image (upload, snapshot), the root's gate, install, seed, disk directory"
  }
  assert {
    condition     = !anytrue([for a in output.box.remake : strcontains(a, "scaleway_instance_ip") || strcontains(a, "terraform_data.sized")])
    error_message = "box.remake never holds a reserved address (nor the type's record: a restore checks no stock)"
  }
  assert {
    condition     = scaleway_instance_server.vm[0].state == "started"
    error_message = "a server made with power off is started for its first install"
  }
  assert {
    condition = scaleway_instance_server.vm[0].ip_ids == tolist([
      "fr-par-1/11111111-1111-1111-1111-111111111111", "fr-par-1/66666666-6666-6666-6666-666666666666",
    ])
    error_message = "the server takes the IPv4 address, then the IPv6 prefix"
  }
  assert {
    condition     = scaleway_instance_server.vm[0].root_volume[0].size_in_gb == 46
    error_message = "the disk: the OS's and the app's GiB, in GB rounded up (42 GiB = 46 GB)"
  }
  assert {
    condition = [for r in scaleway_instance_security_group.vm[0].inbound_rule : "${r.protocol}/${r.port} ${r.ip_range}"] == [
      "TCP/22 203.0.113.0/24", "TCP/443 0.0.0.0/0", "TCP/443 ::/0", "UDP/51820 0.0.0.0/0", "UDP/51820 ::/0",
    ]
    error_message = "firewall: SSH from ssh_sources, each seed port once per source"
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
    source = "./modules/scaleway"
  }
  plan_options {
    refresh = false
  }
  variables {
    power = "off"
  }
  assert {
    condition     = scaleway_instance_server.vm[0].state == "stopped"
    error_message = "power off stops an existing server"
  }
  assert {
    condition     = output.box.made && output.box.address == "198.51.100.10" && output.box.server == "module.app.scaleway_instance_server.vm[0]" && length(output.box.remake) == 9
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
    source = "./modules/scaleway"
  }
  plan_options {
    refresh = false
  }
  assert {
    condition     = scaleway_instance_server.vm[0].state == "started"
    error_message = "power on starts the server again"
  }
  assert {
    condition     = output.box.made && output.box.address == "198.51.100.10" && output.box.server == "module.app.scaleway_instance_server.vm[0]" && length(output.box.remake) == 9
    error_message = "power on leaves the box as it was"
  }
  assert {
    condition     = output.install_power == "on"
    error_message = "powered on: the install records on"
  }
}

# A restore of a box powered off: `-replace` of every address of box.remake (the root's gate
# aside: none here) with the box's export. The new first boot starts the server for the install.
# (`tofu test` ignores a replace address that names nothing: that each one is real is checked by
# the "made" run's remake list and, live, by stowage-deploy's plan check.)
run "restored" {
  command = apply
  module {
    source = "./modules/scaleway"
  }
  plan_options {
    replace = [
      scaleway_instance_server.vm[0],
      terraform_data.first_boot[0],
      scaleway_object.disk[0],
      scaleway_block_snapshot.disk[0],
      scaleway_instance_image.disk[0],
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
    condition     = output.address == "198.51.100.10" && output.box.address == "198.51.100.10"
    error_message = "a restore keeps the reserved address"
  }
  assert {
    condition     = scaleway_instance_server.vm[0].state == "started"
    error_message = "a restore's first boot starts the server, power off or not"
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
    source = "./modules/scaleway"
  }
  plan_options {
    refresh = false
  }
  variables {
    power = "off"
  }
  assert {
    condition     = scaleway_instance_server.vm[0].state == "stopped"
    error_message = "the end of a restore while off stops the server"
  }
  assert {
    condition     = output.install_power == "off"
    error_message = "the end of a restore while off: the install records off"
  }
}

# An existing box's plan (power, upgrade): a type now out of stock or at its end of service is a
# warning, never a refusal.
run "an_existing_box_of_a_type_out_of_stock_is_planned" {
  command = plan
  module {
    source = "./modules/scaleway"
  }
  variables {
    release_version = "2026.12.2"
  }
  override_data {
    target = data.scaleway_instance_server_type.vm[0]
    values = { cpu = 2, ram = 4294967296, availability = "shortage", end_of_service = true }
  }
  expect_failures = [check.instance_type]
}

# A resize to a type out of stock is refused (at apply: the type's record is made again with it,
# so the check waits for it), before the server is changed.
run "a_resize_to_a_type_out_of_stock_is_refused" {
  command = apply
  module {
    source = "./modules/scaleway"
  }
  variables {
    instance_type = "PLAY2-SMALL"
  }
  override_data {
    target = data.scaleway_instance_server_type.vm[0]
    values = { cpu = 4, ram = 8589934592, availability = "shortage", end_of_service = false }
  }
  expect_failures = [terraform_data.size, check.instance_type]
}
