# modules/scaleway without bucket or image_id: the image the release's ship published is looked up
# by the seed's disk.scaleway.cloud_image and booted. Its own state (a file of its own): the
# lookup waits for the seed, which a create makes, so it is read at apply.

mock_provider "scaleway" {
  mock_resource "scaleway_instance_ip" {
    defaults = {
      id      = "fr-par-1/11111111-1111-1111-1111-111111111111"
      address = "198.51.100.10"
    }
  }
  mock_resource "scaleway_instance_security_group" {
    defaults = { id = "fr-par-1/55555555-5555-5555-5555-555555555555" }
  }
  mock_data "scaleway_instance_image" {
    defaults = { id = "fr-par-1/77777777-7777-7777-7777-777777777777" }
  }
  mock_data "scaleway_instance_server_type" {
    defaults = { cpu = 2, ram = 4294967296, availability = "available", end_of_service = false }
  }
}

mock_provider "stowage" {
  mock_resource "stowage_vm_seed" {
    defaults = {
      short_name       = "ex"
      version          = "2026.12.1"
      known_hosts_line = "vm-seed-host-key ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBGADktgUh1K5bZMqZ+iSEcKG/IyZ05d6D04750dfcz4WQAQRiU2jZpb13QoMPel5b+XhNYyRbWRmRh1FHlk227nEdTmddC1FgKUAzNvRs0vzktRQYYssLGA7yBdb8TdHFA=="
      user_data        = "#cloud-config\n"
      app_gib          = 20
      disk             = { scaleway = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = null, disk_gib = 42, cloud_image = "ex-2026-12-1" } }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
      firewall         = { ssh_sources = ["203.0.113.0/24"], open_ports = [] }
    }
  }
}

variables {
  self_address  = "module.app"
  name          = "demo"
  zone          = "fr-par-1"
  instance_type = "PLAY2-MICRO"
  installer     = "registry.example.net/ex/ex-installer@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  ssh_key_file  = "tests/fixtures/id_test"
  ssh_sources   = ["203.0.113.0/24"]
  ipv6          = false
}

run "the_published_image_is_booted" {
  command = apply
  module {
    source = "./modules/scaleway"
  }
  assert {
    condition     = output.image_id == "fr-par-1/77777777-7777-7777-7777-777777777777" && output.image_registered == false
    error_message = "without bucket: the published image is booted, nothing registered"
  }
  assert {
    condition     = !anytrue([for a in output.box.remake : strcontains(a, "scaleway_instance_image") || strcontains(a, "disk_dir")])
    error_message = "a published image is the release's: never remade, no disk directory"
  }
}

# The same box, its release now naming no published image (an override is read again by each
# plan): the lookup refuses, naming bucket and image_id.
run "a_release_that_publishes_none_is_refused" {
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
      disk             = { scaleway = { format = "qcow2", image = "r/ex-disk@sha256:ab", os_gib = 22, image_gib = null, disk_gib = 42, cloud_image = null } }
      size             = { cpus = { min = 2, recommended = 2 }, memory_mib = { min = 2048, recommended = 4096 }, app_gib = { min = 10, recommended = 20 } }
      firewall         = { ssh_sources = ["203.0.113.0/24"], open_ports = [] }
    }
  }
  expect_failures = [data.scaleway_instance_image.release]
}
