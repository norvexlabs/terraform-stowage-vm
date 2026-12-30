# The core (the repository's root module), offline: mocked stowage provider.

mock_provider "stowage" {
  mock_resource "stowage_vm_seed" {
    defaults = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      ctl_path         = "/home/op/.cache/terraform-provider-stowage/installers/1111111111111111111111111111111111111111111111111111111111111111/linux-amd64/ex-stow"
      user_data        = "#cloud-config\n"
      app_gib          = 20
      disk             = { scaleway = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = null, disk_gib = 42, cloud_image = "" } }
      disk_file        = { path = "/d/ex.qcow2", format = "qcow2", sha256 = "ab00000000000000000000000000000000000000000000000000000000000000", image_gib = null, disk_gib = 42 }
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
  self_address   = "module.app.module.core[0]"
  platform       = "scaleway"
  address        = "198.51.100.10"
  server_id      = "fr-par-1/11111111-1111-1111-1111-111111111111"
  server_address = "module.app.scaleway_instance_server.vm[0]"
  remake_extra   = ["module.app.scaleway_instance_server.vm[0]", "terraform_data.created"]
  installer      = "registry.example.net/ex/ex-installer@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  hostname       = "app"
  ssh_key_file   = "tests/fixtures/id_test"
  ssh_sources    = ["203.0.113.0/24"]
  domains        = { console = "console.app.example.net", api = "api.app.example.net", alias = "console.app.example.net" }
  disk_dir       = ".terraform/test-disk-dir"
}

# Plans on an empty state first: the runs after them share one state.

run "static_network_goes_to_the_seed" {
  command = plan
  variables {
    network    = { address = "192.0.2.10/24", gateway = "192.0.2.1", dns = ["192.0.2.1"] }
    interfaces = { uplink = "mac=02:00:00:00:00:01" }
    timezone   = "Europe/Paris"
  }
  assert {
    condition     = stowage_vm_seed.vm.network == "static" && stowage_vm_seed.vm.address == "192.0.2.10/24" && stowage_vm_seed.vm.gateway == "192.0.2.1" && stowage_vm_seed.vm.dns == tolist(["192.0.2.1"]) && stowage_vm_seed.vm.interfaces == tomap({ uplink = "mac=02:00:00:00:00:01" }) && stowage_vm_seed.vm.timezone == "Europe/Paris"
    error_message = "network, interfaces and timezone: the seed's"
  }
}

run "stack_ipv6_goes_to_the_seed" {
  command = plan
  variables {
    stack_ipv6 = true
  }
  assert {
    condition     = stowage_vm_seed.vm.stack_ipv6 == true && stowage_vm_seed.vm.ipv6 == false
    error_message = "stack_ipv6: the seed's, apart from ipv6"
  }
}

run "stack_ipv6_null_follows_ipv6" {
  command = plan
  variables {
    ipv6 = true
  }
  assert {
    condition     = stowage_vm_seed.vm.stack_ipv6 == null && stowage_vm_seed.vm.ipv6 == true
    error_message = "stack_ipv6 left out: null, the seed following ipv6"
  }
}

run "no_network_is_dhcp" {
  command = plan
  assert {
    condition     = stowage_vm_seed.vm.network == "dhcp" && stowage_vm_seed.vm.address == null
    error_message = "network null: DHCP"
  }
}

run "an_ipv6_network_address_is_refused" {
  command = plan
  variables {
    network = { address = "2001:db8::10/64", gateway = "192.0.2.1", dns = ["192.0.2.1"] }
  }
  expect_failures = [var.network]
}

run "a_network_address_without_its_prefix_is_refused" {
  command = plan
  variables {
    network = { address = "192.0.2.10", gateway = "192.0.2.1", dns = ["192.0.2.1"] }
  }
  expect_failures = [var.network]
}

run "box_has_the_contracts_shape" {
  command = apply

  assert {
    condition     = sort(keys(output.box)) == sort(["made", "address", "user", "host_key_line", "short_name", "version", "names", "ctl_path", "server", "remake"])
    error_message = "box: exactly the contract's ten keys"
  }
  assert {
    condition     = output.box.made && output.box.address == "198.51.100.10" && output.box.user == "ops" && output.box.short_name == "ex" && output.box.version == "2026.12.1"
    error_message = "box: made, at the address given, the seed's short name and version"
  }
  assert {
    condition     = output.box.names == tolist(["api.app.example.net", "console.app.example.net"])
    error_message = "box.names: the domains' names, sorted, each once"
  }
  assert {
    condition     = output.box.ctl_path == "/home/op/.cache/terraform-provider-stowage/installers/1111111111111111111111111111111111111111111111111111111111111111/linux-amd64/ex-stow"
    error_message = "box.ctl_path: the seed's"
  }
  assert {
    condition     = output.box.server == "module.app.scaleway_instance_server.vm[0]"
    error_message = "box.server: the address given"
  }
  assert {
    condition = output.box.remake == tolist([
      "module.app.scaleway_instance_server.vm[0]",
      "terraform_data.created",
      "module.app.module.core[0].stowage_vm_install.vm",
      "module.app.module.core[0].stowage_vm_seed.vm",
      "module.app.module.core[0].terraform_data.disk_dir[0]",
    ])
    error_message = "box.remake: the caller's, then the install, the seed and the disk directory, under self_address"
  }
  assert {
    condition     = stowage_vm_install.vm.ssh_allow == toset(["203.0.113.0/24"]) && stowage_vm_seed.vm.ssh_allow == tolist(["203.0.113.0/24"])
    error_message = "ssh_sources: the seed's first boot and the install's kept list"
  }
  assert {
    condition     = stowage_vm_install.vm.private_key_file == "tests/fixtures/id_test" && terraform_data.disk_dir[0].input == ".terraform/test-disk-dir"
    error_message = "state holds the key file and disk directory as given, nothing of this machine's"
  }
  assert {
    condition     = startswith(stowage_vm_seed.vm.disk_dir, "/") && endswith(stowage_vm_seed.vm.disk_dir, "/.terraform/test-disk-dir")
    error_message = "the seed is given the disk directory absolute"
  }
}

# One install, whatever its first install takes (a kit, given material or neither): box.remake
# names it.
# A seed is read once: IPv6 settings other than the box's are refused, not silently dropped.
run "a_changed_stack_ipv6_is_refused_on_a_made_box" {
  command = plan
  variables {
    stack_ipv6 = true
  }
  expect_failures = [stowage_vm_install.vm]
}

run "a_changed_ipv6_is_refused_on_a_made_box" {
  command = plan
  variables {
    ipv6 = true
  }
  expect_failures = [stowage_vm_install.vm]
}

run "given_material_goes_to_the_one_install" {
  command = plan
  variables {
    given    = "project: ex\n"
    disk_dir = null
  }
  assert {
    condition     = contains(output.box.remake, "module.app.module.core[0].stowage_vm_install.vm") && !anytrue([for a in output.box.remake : strcontains(a, "disk_dir")])
    error_message = "box.remake: the one install, and no disk directory without disk_dir"
  }
}

# A restore: every remake address replaced (here the core's own), the export given.
run "a_restore_waits_for_the_export_and_expects_no_kit" {
  command = apply
  plan_options {
    replace = [stowage_vm_seed.vm, stowage_vm_install.vm, terraform_data.disk_dir[0]]
  }
  variables {
    restore_pending = true
    secrets_export  = "export: true\nproject: ex\n"
    kit_version     = "app"
  }
  assert {
    condition     = stowage_vm_seed.vm.await_secrets == true && stowage_vm_install.vm.kit_wo_version == null
    error_message = "restore_pending: the seed waits for the export, the install expects no kit"
  }
}

# The backup a restore loads is proven by its seal: loaded unchecked on the operator's word alone.
run "a_restored_backup_must_be_proven" {
  command = plan
  plan_options {
    replace = [stowage_vm_seed.vm, stowage_vm_install.vm, terraform_data.disk_dir[0]]
  }
  variables {
    restore_pending  = true
    secrets_export   = "export: true\nproject: ex\n"
    restore_object   = "ex-20261201-030000.sql.gz.age"
    restore_identity = "AGE-SECRET-KEY-TEST"
  }
  assert {
    condition     = stowage_vm_install.vm.restore.object == "ex-20261201-030000.sql.gz.age" && stowage_vm_install.vm.restore.unrecorded == false
    error_message = "restore_unrecorded left out: the backup is not loaded unchecked"
  }
}

run "restore_unrecorded_loads_a_backup_nothing_proves" {
  command = plan
  plan_options {
    replace = [stowage_vm_seed.vm, stowage_vm_install.vm, terraform_data.disk_dir[0]]
  }
  variables {
    restore_pending    = true
    secrets_export     = "export: true\nproject: ex\n"
    restore_object     = "ex-20261201-030000.sql.gz.age"
    restore_identity   = "AGE-SECRET-KEY-TEST"
    restore_unrecorded = true
  }
  assert {
    condition     = stowage_vm_install.vm.restore.unrecorded == true
    error_message = "restore_unrecorded: the install's restore.unrecorded"
  }
}

# A byo box made again: its seed waits for the export in the byo mode, the export bringing the
# certificate (the provider plans it from 0.15.0).
run "a_byo_restore_waits_for_the_export_in_its_mode" {
  command = plan
  plan_options {
    replace = [stowage_vm_seed.vm, stowage_vm_install.vm, terraform_data.disk_dir[0]]
  }
  variables {
    restore_pending = true
    secrets_export  = "export: true\nproject: ex\n"
    tls             = "byo"
  }
  assert {
    condition     = stowage_vm_seed.vm.await_secrets == true && stowage_vm_seed.vm.tls == "byo"
    error_message = "a byo restore: the seed waits for the export, in the byo mode"
  }
}

# The ordinary apply that ends a restore (restore_pending false): the install records no change
# of kit_wo_version, which counts at a create alone.
run "the_end_of_a_restore_changes_no_kit_version" {
  command = plan
  variables {
    kit_version = "app"
  }
  assert {
    condition     = stowage_vm_install.vm.kit_wo_version == null
    error_message = "kit_wo_version stays as the restore's create recorded it"
  }
}

# A first install (the seed and install made, here by a replace).
run "a_kit_is_expected_at_a_first_install" {
  command = plan
  plan_options {
    replace = [stowage_vm_seed.vm, stowage_vm_install.vm]
  }
  variables {
    kit         = "-----BEGIN STOWAGE KIT-----"
    kit_code    = "code"
    kit_version = "app"
  }
  assert {
    condition     = stowage_vm_seed.vm.await_secrets == false && stowage_vm_install.vm.kit_wo_version == "app"
    error_message = "a first install with a kit: kit_wo_version says it is expected"
  }
}

# kit_version says a kit is expected: beside given material it is refused at the variable, before
# the provider's own refusal of a kit beside given material.
run "given_material_with_kit_version_is_refused" {
  command = plan
  variables {
    given       = "project: ex\n"
    kit_version = "app"
  }
  expect_failures = [var.kit_version]
}

run "an_export_with_a_kit_is_refused" {
  command = plan
  variables {
    restore_pending = true
    secrets_export  = "export: true\nproject: ex\n"
    kit             = "-----BEGIN STOWAGE KIT-----"
    kit_code        = "code"
  }
  expect_failures = [stowage_vm_install.vm]
}

run "an_export_with_given_material_is_refused" {
  command = plan
  variables {
    restore_pending = true
    secrets_export  = "export: true\nproject: ex\n"
    given           = "project: ex\n"
  }
  expect_failures = [stowage_vm_install.vm]
}

# The install always keeps ssh_sources (ssh_allow), whatever the seed's first-boot list was: an OS
# without the ssh-allow verb is the provider's to answer, never the module's.
run "ssh_sources_are_always_the_installs_ssh_allow" {
  command = plan
  variables {
    ssh_sources = ["198.51.100.0/24", "2001:db8::/32"]
  }
  assert {
    condition     = stowage_vm_install.vm.ssh_allow == toset(["198.51.100.0/24", "2001:db8::/32"]) && stowage_vm_seed.vm.ssh_allow == tolist(["203.0.113.0/24"])
    error_message = "ssh_sources: the install's ssh_allow, never held to the seed's first-boot list"
  }
}

run "ssh_sources_null_is_refused" {
  command = plan
  variables {
    ssh_sources = null
  }
  expect_failures = [var.ssh_sources]
}

run "a_self_address_that_is_no_module_is_refused" {
  command = plan
  variables {
    self_address = "scaleway_instance_server.vm"
  }
  expect_failures = [var.self_address]
}

# The install records the power the cloud module gives its server: on by default, off as given.
run "power_left_out_is_on" {
  command = plan
  assert {
    condition     = stowage_vm_install.vm.power == "on"
    error_message = "power left out: the install's is on"
  }
}

run "the_install_takes_power_off" {
  command = plan
  variables {
    power = "off"
  }
  assert {
    condition     = stowage_vm_install.vm.power == "off"
    error_message = "power off: the install records it"
  }
}

run "power_other_than_on_or_off_is_refused_by_the_core" {
  command = plan
  variables {
    power = "stopped"
  }
  expect_failures = [var.power]
}

# The VM authorizes the key its seed gave the first boot, and the seed ignores changes: another
# ssh_key_file would plan the install alone, which could not log in, so it is refused.
run "another_ssh_key_is_refused" {
  command = plan
  variables {
    ssh_key_file = "tests/fixtures/id_other"
  }
  expect_failures = [stowage_vm_install.vm]
}

# The shared state holds id_test's seed: a refusal here fails the plan, and so the run.
run "the_same_key_with_another_comment_and_spacing_holds" {
  command = plan
  variables {
    ssh_key_file = "tests/fixtures/id_recommented"
  }
  assert {
    condition     = stowage_vm_install.vm.private_key_file == "tests/fixtures/id_recommented"
    error_message = "the seed's key, another comment and spacing: the install is planned"
  }
}

# The refusal's way on, once protection is lowered: a restore's replaced seed gives the new key,
# which the check takes.
run "a_restore_takes_another_ssh_key" {
  command = plan
  plan_options {
    replace = [stowage_vm_seed.vm, stowage_vm_install.vm, terraform_data.disk_dir[0]]
  }
  variables {
    deletion_protection = false
    restore_pending     = true
    secrets_export      = "export: true\nproject: ex\n"
    ssh_key_file        = "tests/fixtures/id_other"
  }
  assert {
    condition     = stowage_vm_seed.vm.ssh_public_key == file("tests/fixtures/id_other.pub") && stowage_vm_install.vm.private_key_file == "tests/fixtures/id_other"
    error_message = "a restore: the new seed and the install take the new key"
  }
}

# Unprotected too: the key is checked whatever else the plan changes.
run "another_ssh_key_is_refused_without_deletion_protection" {
  command = plan
  variables {
    ssh_key_file        = "tests/fixtures/id_other"
    deletion_protection = false
  }
  expect_failures = [stowage_vm_install.vm]
}

# A lost private key: the path's .pub holding the seed's key (id_test has no private key here)
# passes the check, and the plan lowers deletion_protection with no attribute the VM applies
# changed (whether the apply reaches the VM is the provider's: its settings-only update).
run "a_lost_private_key_still_lowers_deletion_protection" {
  command = plan
  variables {
    deletion_protection = false
  }
  assert {
    condition     = stowage_vm_install.vm.deletion_protection == false && stowage_vm_install.vm.version == "2026.12.1" && stowage_vm_install.vm.ssh_allow == toset(["203.0.113.0/24"])
    error_message = "the seed's .pub without its private key: deletion_protection lowered, nothing the VM applies changed"
  }
}

# The app's reach of the backup settings: as given, and the install's own when left out.
run "backup_open_goes_to_the_install" {
  command = plan
  variables {
    backup = { recipients = ["age1test"], keep_local = 3, open = false }
  }
  assert {
    condition     = stowage_vm_install.vm.backup.open == false && stowage_vm_install.vm.backup.keep_local == 3
    error_message = "backup.open: the install's"
  }
}

run "a_metered_uplink_is_not_allowed_unless_asked" {
  command = plan
  assert {
    condition     = stowage_vm_install.vm.allow_metered == null
    error_message = "allow_metered left out: not given to the install"
  }
}

run "allow_metered_goes_to_the_install" {
  command = plan
  variables {
    allow_metered = true
  }
  assert {
    condition     = stowage_vm_install.vm.allow_metered == true
    error_message = "allow_metered: the install's"
  }
}
