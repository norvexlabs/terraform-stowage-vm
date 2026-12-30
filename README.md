# terraform-stowage-vm

Shared OpenTofu modules that make one Stowage release run as one VM (a **box**) and output it
in the shape stowage-deploy's root contract (v1) needs. Every product root composes its boxes
from these modules instead of keeping its own copy. Built on the `norvexlabs/stowage` provider
0.24.0 (`modules/vsphere`'s power needs its `stowage_vm_power` through vCenter's API,
`modules/truenas`'s stop its `stowage_truenas_vm_stop`). A box's release is built by **Stowage
0.64.0 or later**: provider 0.24.0's `stowage_vm_seed` reads the seed's typed host keys (machine
format 2) and pins the VM by its P-384 host key.

## The stack, end to end

<p align="center"><a href="https://github.com/norvexlabs/stowage"><img src="docs/img/stack-1.svg" alt="1. Stowage, package and run: builds a product once, signs it and publishes it; its installer runs it on Docker, Kubernetes or a VM, and keeps caring for it" width="180"></a><a href="https://github.com/norvexlabs/terraform-provider-stowage"><img src="docs/img/stack-2.svg" alt="2. OpenTofu provider, declare it: makes an install part of your infrastructure code, beside the machine or cluster it runs on" width="180"></a><a href="https://github.com/norvexlabs/terraform-stowage-vm"><img src="docs/img/stack-3.svg" alt="3. VM module, one machine (you are here): turns a product into one ready VM on a cloud, written once for every product and every cloud" width="180"></a><a href="https://github.com/norvexlabs/stowage-deploy"><img src="docs/img/stack-4.svg" alt="4. stowage-deploy, whole stacks: deploys several products together from one command, then backs them up, upgrades and restores them" width="148"></a><br><sub>Each box links to its project. Use only what you need: each project works alone, on top of the ones before it.</sub></p>

**terraform-stowage-vm is the one-machine layer.** It makes one Stowage release run as one VM (a
**box**) on one cloud: Scaleway, TrueNAS SCALE or vSphere. It builds the cloud's resources from
the provider's `stowage_vm_seed` and installs the release with `stowage_vm_install`, so a
product's roots compose their boxes instead of each keeping its own copy. It hands each box on as
its `box` output, the shape stowage-deploy's root contract reads.

## Layout

| Path | What it is |
|---|---|
| `/` (root module) | the cloud-agnostic **core**: `stowage_vm_seed`, `stowage_vm_install`, the `box` output |
| `modules/scaleway` | one box on Scaleway: reserved addresses, image, security group, server; calls the core (`source = "../.."`) |
| `modules/truenas` | one box on TrueNAS SCALE 25.04 or later: a given static address, zvol, VM, NICs, seed ISO, power; calls the core |
| `modules/vsphere` | one box on VMware vSphere through vCenter: a given static address, the VM from the release's OVA, NICs, seed ISO, power; calls the core. Tested offline only |
| `examples/scaleway-basic`, `examples/truenas-basic`, `examples/vsphere-basic` | the smallest contract root on each: one box, `output "boxes"` |
| `tests/` | `tofu test` files, run offline with mocked providers; the shell steps' tests |
| `Makefile` | the gate: `make check` ([Tests](#tests)) |

A root calls `modules/<cloud>`, never the core directly: the core needs a server's id and
address that only a cloud module has.

## Use

The module reaches a deployment from the OCI registry alone, as a signed OpenTofu module package
pinned by digest (`ghcr.io/norvexlabs/terraform-stowage-vm@sha256:…`; each release's digest is in
its GitHub release notes), never from a git checkout. A Stowage product vendors it in its own
package — `opentofu.modules` in its `stowage.yaml`, which `stowage ship` pulls by that digest and
writes at `modules/vm/` — and its roots call a nested module there:

```yaml
opentofu:
  dir: deploy/opentofu
  modules:
    vm: ghcr.io/norvexlabs/terraform-stowage-vm@sha256:<64 hex>
```

```hcl
module "app" {
  source = "../modules/vm/modules/scaleway"

  self_address = "module.app"   # this call's own address (see below)
  name         = var.slug
  zone         = var.zone
  # … the release, SSH, the product's inputs: see the inputs table
}

output "boxes" {
  value = { app = module.app.box }
}
```

A root that is no product's sources the package directly (OpenTofu 1.11 or later, as the modules require):
`source = "oci://ghcr.io/norvexlabs/terraform-stowage-vm//modules/scaleway?digest=sha256:<64 hex>"`.
Pin the digest, never a tag: `.terraform.lock.hcl` locks providers only. The package is signed
(`cosign verify` with the release's identity, see [Releasing](#releasing)); `ship` and an `oci://`
source trust the digest pinned, and read no signature.

The root configures the providers. `stowage` takes the root contract's `registry_pull_user`,
`registry_pull_password` and `release_public_key_files` (each file a PEM public key, or the identity
of the GitHub workflow that signs the release, which the provider takes from 0.22.0); `scaleway` takes `project` and the
zone; `truenas` takes `insecure` (a self-signed certificate) and reads its endpoint and API key from
the environment (`TRUENAS_ENDPOINT`, `TRUENAS_API_KEY`), which modules/truenas's stop before a
destroy reads too, with `TRUENAS_INSECURE_SKIP_VERIFY=1` (or `TRUENAS_CA_CERT`) exported for a
self-signed certificate: `insecure` does not reach it; `vsphere` reads vCenter and its account from
the environment (`VSPHERE_SERVER`, `VSPHERE_USER`, `VSPHERE_PASSWORD`, and
`VSPHERE_ALLOW_UNVERIFIED_SSL` for a self-signed certificate). The `stowage` provider also takes the SSH key every install is logged in with: `private_key_file =
var.ssh_key_file` in its block, or `STOWAGE_PRIVATE_KEY_FILE` in the environment (stowage-deploy
0.13.0 and later sets it on every run). With neither, ssh's agent and default keys are tried, and a
box whose key is not among them is made, then fails its install's login: give the key and apply again.
The modules declare none of these: a module that configured a provider could not be
repeated with `for_each`. A root that gives two boxes different registries, or
different `ssh_key_file`s, passes an aliased provider to one (`providers = { stowage = stowage.icar }`):
a provider logs in to every box it serves with its one key.

The provider is in no registry yet. Install its signed release into OpenTofu's local mirror
(`~/.terraform.d/plugins/registry.opentofu.org/norvexlabs/stowage/0.24.0/<os>_<arch>/`).

## The `self_address` convention

The contract's `box.server` and `box.remake` are **full resource addresses as the root sees
them**: stowage-deploy hands them to `apply -replace=…`, and checks power plans against them.
OpenTofu gives no module its own address, so the caller states it:

- `self_address` is the module call's address in the root: `module.app`, or `module.relay["r1"]`
  for a call with `for_each` (`module.relay[each.key]` can be written as
  `"module.relay[\"${each.key}\"]"`). In a deeper call, the full path is
  `module.stack.module.app`.
- `modules/scaleway` prefixes its own resources with it (`module.app.scaleway_instance_server.vm[0]`).
  It gives the core `"<self_address>.module.core[0]"`, and the core prefixes the seed and
  install with that.
- A wrong `self_address` passes `tofu validate` and plans fine. Only stowage-deploy's plan check
  catches it, because no install in the plan is then named by any box's `remake`. Validation
  rejects anything that is not a module address.

## The box

`box` = `{made, address, user, host_key_line, short_name, version, names, ctl_path, server,
remake}` (contract rule 4).

| Key | Made | Reserved (`make = false`) |
|---|---|---|
| `made` | true | false |
| `address` | the reserved IPv4 (Scaleway), the given one (TrueNAS, vSphere) | the same |
| `user` | the VM's SSH user | the same |
| `host_key_line` | the VM's own key, once installed | null |
| `short_name`, `version` | the seed's short name, the install's release | null |
| `names` | the `domains`' values, sorted, each once | the same |
| `ctl_path` | the seed's `<short>-stow` for this machine | null |
| `server` | what power changes: `<self_address>.scaleway_instance_server.vm[0]`, `<self_address>.truenas_vm_power.vm[0]`, `<self_address>.stowage_vm_power.vm[0]` (vSphere) | null |
| `remake` | see below | `[]` |

`remake` holds, on Scaleway (TrueNAS: [below](#modulestruenas); vSphere: [below](#modulesvsphere)):

- the server, and its first-boot record `terraform_data.first_boot[0]` (so a restored server
  starts for its install);
- with a registered image, the upload, snapshot and image: `scaleway_object.disk[0]`,
  `scaleway_block_snapshot.disk[0]`, `scaleway_instance_image.disk[0]`;
- the caller's `remake_extra` (the root's create gate);
- the install, `module.core[0].stowage_vm_install.vm`;
- the seed, `module.core[0].stowage_vm_seed.vm`;
- with a registered image, `module.core[0].terraform_data.disk_dir[0]` (a restore on another
  machine makes the directory again).

It never holds the reserved addresses (`scaleway_instance_ip.v4`, `.v6[0]`). A restore never
plans their destroy, so they are kept. Nothing uses `prevent_destroy`.

**Power** (`power = "on" | "off"`) is the server's `state` (started or stopped, the disk and
addresses kept) and the install's `power`, both from that one input. What the install does with
its `power` (nothing reaches a VM recorded `off`; what a power plan may change beside it) is
[`stowage_vm_install`'s `power`](https://github.com/norvexlabs/terraform-provider-stowage/blob/main/docs/resources/vm_install.md). What the module adds:
- a server's first boot (its create, a restore) starts it whatever `power` says, so the install can
  run, and the install records `on`; `power = "off"` applies from the next apply. Its record is
  made just before the server (the server's state reads it), after the seed, the size gate, the
  registered image, the security group and the addresses: an apply refused or failed before then
  leaves none, and its retry is a first boot still; a failed create of the server itself (a type
  out of stock after the size gate, a quota) leaves it (below);
- the server is stopped before the install records `off` (the install depends on it): a power-off
  apply that fails between the two leaves the install's `on` with the server stopped, and a
  refresh then fails to reach the VM. Plan the power off again with `-refresh=false`: it records
  `off`, the server already stopped.

**A first apply that fails after the first-boot record is made** (here, a failed create of the
server: out of stock after the size gate, a quota) leaves it, so the retry is no first boot: with
`power = "off"`, the install's create is refused. Retry with `power = "on"` (the install runs;
power off after it), or replace the record on the retry, which makes the retry a first boot:
`tofu apply -replace='<self_address>.terraform_data.first_boot[0]'` (with `self_address =
"module.app"`: `-replace='module.app.terraform_data.first_boot[0]'`); under stowage-deploy,
`stowage-deploy tf <slug> <unit> [<name>] apply -replace='<self_address>.terraform_data.first_boot[0]'`
(its `tf` gives the variables an ordinary run gives the unit).

**Create-time signals.** `terraform_data.first_boot` (made with the server) and
`terraform_data.sized` (made again at each change of `instance_type`) hold the plan's time. Their
output equals `plantimestamp()` only in the plan that makes them. That is how the module tells a
create or resize from an existing box's plan. `plantimestamp()` is to the second, so the tests
wait a second after a create.

**Instance type.** It is read from Scaleway at each plan of a made box. Out of stock, or under
the release's least size, is refused only at a create or a resize, at apply and before the server
is made or changed. In any other plan (power, upgrade, restore), out of stock, end of service or
under the recommended size is a warning (`check.instance_type`).

**Image.** It comes from, in order:
1. `image_id`;
2. otherwise, with `bucket`, the release's disk, registered here (upload, snapshot, image);
3. otherwise, the image the release's ship published, looked up by the seed's
   `disk.scaleway.cloud_image`. A release that names none is refused, naming `bucket` and
   `image_id`.

The switch is `bucket` because the choice must be known at plan, and the seed's `cloud_image` is
unknown until the seed is made. The root volume is the OS's and the app's recommended space,
never under the seed's `disk_gib` (which the provider keeps over the image's own size).

**Reserved**: with `make = false`, only the IPv4 address (and IPv6 prefix) are made. Another
box's inputs can name them before this box exists. Setting `make = true` later makes the VM at
those addresses.

**Restore** is `apply -replace=<each remake address>` with `restore_pending = true` and the
box's `secrets_export`. Then:
- the new seed waits for the export (`await_secrets`);
- the install takes the export as `secrets_wo`, expects no kit (`kit_wo_version` null), and
  reaches the new VM by the new seed's one-time key;
- `restore_object` loads the backup, once its seal proves it.

**A backup nothing proves.** From Stowage 0.74.0 a backup carries a seal, which proves it to an
install made from an export holding `STOWAGE_BACKUP_KEY`. A backup an earlier release took, or an
export one wrote (it lacks that key), proves nothing: the restore is refused and nothing is loaded.
The create's apply still succeeds, with the warning `Restoring <object> failed`: the box is
installed, without its data. The warning quotes the installer's reason, and names the provider's
`restore.unrecorded`, which is this module's `restore_unrecorded`. If you made that backup, apply again
with `restore_unrecorded = true`, the same `restore_object` and `restore_identity`, and no
`-replace`: the pending restore runs again, unchecked. Knowing it beforehand (such a backup or
export), give `restore_unrecorded = true` in the restore's own apply. A backup that differs from
its seal is refused whatever it says: give another `restore_object`.

The new seed's release is built by Stowage 0.64.0 or later, as every seed is (provider 0.24.0
refuses an older one at the seed): a box on an older release is upgraded before it is made again.
Its install waits for no readiness until the restore has run, so a release whose readiness hangs on
data the backup brings becomes ready once it is loaded. A restore a create left pending (it failed, or was
cut) is retried by the next apply before an upgrade, rollback or NIC attach of that apply
(provider 0.15.1).

A kit or `given` beside the export is refused (contract rule 8). A `byo` box (`tls = "byo"`) is
made again the same way: its export brings the certificate, key and CA. `kit_wo_version` counts at a
create alone (`ignore_changes`), so the ordinary apply that ends a restore (`restore_pending =
false`) shows no install change for it.

**State holds nothing of the operator's machine.** The install's `private_key_file` is left out: the
root gives the key to the provider (above, where it configures the providers), so each operator's run logs in with its own
path. A box made by module 0.10.0 or earlier has the path taken out of its state by its next apply,
in place, with nothing run on the VM; when that path is another machine's, the refresh before it
fails: apply once with `-refresh=false`.
`disk_dir` is stored as given and expanded where it is used. Give it as `~/…` or an
absolute path, so every operator's plan shows no change.

**The SSH key is the seed's.** The VM authorizes the public key its seed gave the first boot,
and the seed ignores later changes. So a plan whose `ssh_key_file`'s `.pub` holds another key
(compared by type and key, its comment, spacing and a leading byte-order mark aside) refuses
the install, protected or not, naming the seed's key. Moving the same key to another path
holds. The module knows the seed's key alone: a key added on the VM by hand is not seen, and a
seed holding no key is not compared. The ways on:
- give back the `ssh_key_file` the box was made with (the refusal's `grep -lF '<key>'
  ~/.ssh/*.pub` names its `.pub` if it is there);
- to change the key, or without the private key: first, with that path's `.pub` holding the
  seed's public key (the refusal prints it; the private key may be gone), apply
  `deletion_protection = false` with `-refresh=false`. That changes the provider's settings
  alone and reaches no VM (unless a network interface is pending on it, which the provider
  applies over SSH). Then make the box again with the new key by a restore (the new
  `ssh_key_file`, given to the provider too, by its `private_key_file` or
  `STOWAGE_PRIVATE_KEY_FILE`, an aliased provider of the box's own when others keep the old key;
  `-refresh=false` too: a refresh would log in to the VM as it is with the
  new key), whose new seed takes it,
  or retire it by a destroy with `-refresh=false` (a VM install's destroy forgets it).

**Deletion protection** (`deletion_protection`, default true) is the install's: a destroy or
replace of the install is refused until an ordinary apply of `false`. The server's destroy waits
for the install's, so a refused install stops the apply before the VM goes.

## Inputs (`modules/scaleway`)

The root contract's names where it has one. Ephemeral inputs are never in state or a plan.

| Input | Type | Default | Meaning |
|---|---|---|---|
| `self_address` | string | required | this call's address in the root (above) |
| `make` | bool | true | false: reserved, addresses only |
| `power` | `"on"`/`"off"` | `"on"` | the server's state, and the install's record of it |
| `name` | string | required | the Scaleway resources' name: the slug, plus a suffix for every unit but one (rule 10) |
| `zone` | string | required | every resource's zone, e.g. `fr-par-1` |
| `instance_type` | string | required | checked against the release's least and recommended size |
| `ipv6` | bool | true | reserve a routed IPv6 prefix; IPv6 on in the seed |
| `stack_ipv6` | bool | null | IPv6 on the stack's network apart from the server's link (null: follows `ipv6`); `ipv6 = false, stack_ipv6 = true` is a box reached over an overlay (a mesh VPN): no prefix reserved, the front serving overlay clients by their own IPv6 address; Stowage 0.67.0 or later; read when the box is made, a change later refused (as `ipv6`'s) |
| `image_id` | string | `""` | an image of the release's disk in the zone |
| `bucket` | string | `""` | with `image_id` empty: register the disk through this bucket (zone's region); empty: the published image |
| `disk_dir` | string | `~/.cache/terraform-stowage-vm/disks` | where the disk is written before its upload |
| `port_sources` | map(list(string)) | `{}` | `<tcp\|udp>/<port>` (no leading zeros) → sources: narrows, closes (`[]`) or opens a port over the seed's |
| `tags` | list(string) | `[]` | tags on the IPs, security group, server, snapshot and image, and on the upload (each a key valued `true`: at most 10, each 1 to 128 letters, digits, spaces or `+ - = . _ : / @`) |
| `gate` | string | null | a value (the root's create gate's id) everything is made after |
| `remake_extra` | list(string) | `[]` | the root's own addresses a restore replaces too (the gate) |
| `installer` | string | required | the box's installer by digest (`installers[<box>]`) |
| `release_version` | string | null | the release the VM runs; null: the seed's |
| `hostname` | string | `name` | the VM's host name, fixed at its first boot |
| `user` | string | `"ops"` | the VM's SSH user |
| `ssh_key_file` | string | required | the private key here, whose `.pub` is read at every plan: it goes in the seed, and must stay that key (see below). The root gives the same path to the provider, which logs in with it |
| `ssh_sources` | list(string) | required | CIDRs SSH answers, written masked as the install's `ssh_allow` takes them (the provider refuses another form): the security group, the seed, the install's `ssh_allow`; never null |
| `add_hosts` | map(string) | null | host records, name → IP |
| `tls` | string | null | the front's TLS mode |
| `domains` | map(string) | `{}` | route → domain; `box.names` |
| `inputs` | map(string) | `{}` | non-secret inputs |
| `secret_inputs` (eph.) | map(string) | null | secret inputs, sent again with `secret_inputs_version` |
| `secret_inputs_version` | number | null | raised to send them again |
| `secret_rotations` | map(number) | null | a raised number rotates that generated secret |
| `await_secrets` | bool | false | the first install waits for `secrets` |
| `secrets` (eph.) | string | null | a new install's secrets file, made by the root |
| `secrets_export` (eph.) | string | null | this box's export, at a restore only |
| `restore_pending` | bool | false | true from a restore's apply until its backup is restored |
| `given` (eph.) | string | null | `install --given` YAML for the first install; refused beside a kit by the provider |
| `kit`, `kit_code` (eph.) | string | null | a handoff kit and its code for the first install |
| `kit_version` | string | null | says a kit is expected at the first install; refused with `given` (leave it null there) |
| `backup` | object | null | the install's backup settings: `recipients`, one of `destination` and `keep_local`, and optionally `retention_days`, `schedule`, `profile` and `open` (true: the app may change the destination, recipients and retention too; false: it may not; left out: the install's; Stowage 0.77.0 or later, provider 0.23.0) |
| `backup_rclone_config` (eph.), `backup_rclone_config_version` | | null | the destination's rclone config, sent with its version |
| `restore_object` | string | null | at a restore: the backup the create loads, once its seal proves it |
| `restore_unrecorded` | bool | false | true loads a backup nothing proves, unchecked: only for an earlier release's (before Stowage 0.74.0) backup or export, and only for a backup you made ("A backup nothing proves", above) |
| `restore_identity` (eph.) | string | null | the age identity that decrypts it |
| `deletion_protection` | bool | true | the install refuses destroy and replace |
| `allow_rollback`, `plan_dry_run` | bool | false, true | the install's |
| `allow_metered` | bool | null | true: an upgrade, and `plan_dry_run`'s dry run of it, runs while the VM's uplink in use is metered, which a release with uplinks otherwise refuses; the VM's OS built by Stowage 0.77.0 or later (an older one refuses that upgrade, its release unchanged: take it out; so does a plan that replaces the install, as with `-replace`, which OpenTofu plans as an upgrade first: take it out for that apply, and give it back after); provider 0.23.0 |

The core (root module) takes the same release and install inputs. In addition it takes
`platform`, `address`, `server_id`, `server_address`, `remake_extra` and `power` (`"on"`/`"off"`,
default `"on"`: the power the server is given, its first boot included, which the install
records) from the cloud module,
`disk_dir` (null: no disk), `ipv6` (default false), `stack_ipv6` (default null: follows `ipv6`), `network` (`{address, gateway, dns}`: static
addressing; null: DHCP), `interfaces` (role → the seed's NIC spec; null: none) and `timezone`
(null: UTC). Its outputs: `box`, `user_data`, `install_id`, `install_power` (the install's
`power`) and `seed`. Its `seed` output gives a cloud module what it makes the server from: `id`, `name` (the project's), `installer`,
`hostname`, `short_name`, `version`, `disk`, `disk_file`, `app_gib`, `size`, `firewall`,
`meta_data` (the NoCloud meta-data beside `user_data`), `ctl_path`, `interfaces`, `nics`, `capabilities` (what the Stowage that built the release offers; no module reads it) and
`network` (the seed's `address`, `gateway` and `dns`).

## Outputs (`modules/scaleway`)

| Output | Meaning |
|---|---|
| `box` | the contract's box |
| `address`, `address6` | the reserved IPv4 and IPv6 prefix, for the root's DNS records |
| `project` | the release's project name (the seed's `name`); null while reserved |
| `server_id`, `seed_id`, `install_id` | null while reserved |
| `install_power` | the install's `power`: `on` when `power` is on and at the server's first boot (a create, a restore), else `off`; unknown in a create's or restore's plan, null while reserved |
| `image_id` | the image the server was made from (null while reserved) |
| `image_registered` | whether the module registered the disk as the image |
| `firewall` | what the security group admits |

No DNS record is made: the root makes its records from `address` and `address6`, and they are
never in `remake`.

## `modules/truenas`

One box on TrueNAS SCALE 25.04 or later, made with `truenas/truenas` 1.9.3. Applied on a TrueNAS
SCALE 25.10 host with provider 0.10.0: reserved then made, made again by `-replace` over `remake`
(same address and MACs, the stop step run on the running VM), a second operator's plan without
change, destroyed with nothing left; with provider 0.13.0, powered off (`truenas_vm_power` and the
install's `power` alone), a refreshing plan of the stopped VM without change, powered on again the
same way. **Not proven yet**: a restore (`restore_pending` with a secrets export).

**The address is given.** TrueNAS has no address to reserve: `address` is the VM's static IPv4
address with its prefix, on the network its primary NIC attaches to (`attach`), with `gateway`
and `dns`. Keep it out of every DHCP pool. The seed configures it (`network = "static"`), so a
restore keeps it. Reserved (`make = false`) makes nothing; `box.address` is that address.

**NICs.** The primary NIC attaches to `attach`; each `extra_nics` role to its own bridge, with a
static address or none. A release that declares NIC roles (its `host.interfaces`) gets them named
by MAC in the seed: `primary_role` names the primary's role (`uplink`; lower-case letters, digits,
`_` and `-`, a letter first), and `extra_nics` needs it.
Each MAC is `macs[<role>]` when given (an adopted VM's own), else derived from `address` and the
role: `02:` and the first five bytes of `sha256("<address>/<role>")`, the same on every plan and
machine. The role is `primary` without `primary_role`. `extra_nics` without `primary_role`, a MAC
for a role that is neither, two roles sharing a MAC, an extra NIC with the primary's role and an
address that is not IPv4 with its prefix are refused. The seed is made once, and TrueNAS refuses to change a running VM's devices,
so a role, MAC, bridge (`attach`, an extra NIC's), `address`, `gateway` or `dns` changed after the
VM is made is refused at plan, naming the remedy.

**A LAN behind the VM.** A release may join some of its NICs (ports) into a LAN of its own, on which
the VM leases addresses. The seed names each port's LAN (`nics[role].bridge`: Stowage 0.74.0 or
later, provider 0.23.0). A port with the same `attach` as a NIC outside that LAN is refused, as the
VM would lease addresses on that NIC's network. The seed tells, so at a create the refusal comes
during the apply: after the seed, before the zvol and the VM. Give the port an `attach` of its own
and apply again. A restore keeps the NICs' record, and an older seed named no LAN, so a box made
with such an `attach` is refused by its restore: check it before (once refused, the old VM is
gone), or give the corrected `attach` with `-replace='<self_address>.terraform_data.nics_made[0]'`
beside the restore's addresses. Not told: two names that lead to one network outside the module,
and two ports of one LAN on one network (a loop).

**Size.** `cpus` and `memory_mib` default to the release's recommended, `disk_gib` to the seed's
`disk_file.disk_gib`. Under the release's least (its `min`, the disk its `os_gib` plus the app's
`min`, never under `image_gib`) the plan is refused before anything is made; under its
recommended, a warning (`check.size`). The zvol only grows: truenas/truenas updates `volsize` in
place, and a smaller `disk_gib` fails at apply, as TrueNAS refuses it, before anything else
changes (the VM, its devices, power and install all wait for the zvol).

**What is made**, by `truenas/truenas` and, for what it cannot declare, the seed's `ctl_path` at
the create (`<short>-stow vm truenas import-image|seed`, run by `local-exec` with
`TRUENAS_INSECURE_SKIP_VERIFY` from `insecure`, reading `TRUENAS_ENDPOINT` and `TRUENAS_API_KEY`
from the environment) and the stowage provider's `stowage_truenas_vm_stop` at a destroy (its
variables all from the environment, `TRUENAS_INSECURE_SKIP_VERIFY` included):

- `truenas_dataset.staging` (`<pool>/<parent_dataset>/<name>-staging`, the name without its dashes, lower-cased): the uploads;
- `truenas_zvol.disk` (`<pool>/<parent_dataset>/<name>`), into which `import-image` writes the
  release's disk once (`disk_dir` holds it on this machine);
- the NoCloud seed ISO of the seed's `user_data` and `meta_data` (`terraform_data.seed`, through
  `seed-upload.sh`; `xorriso` on this machine), uploaded by `seed`. It is built in a private
  directory of the system's temporary directory (`mktemp -d`: `$TMPDIR`, else `/tmp`), opened,
  and the directory removed before the upload starts: the step then becomes the installer itself
  (`exec`), which reads the ISO from that open descriptor (`SEED=/dev/fd/3`), and the system frees
  it when the installer ends, however it ends (`/dev/fd` is needed: on Linux, `/proc` mounted;
  without it the step is refused before the upload). The one-time host key it holds is on this
  machine's disk only while the ISO is built (under a second; a kill in that moment can leave the
  directory until the system clears it), and the process OpenTofu runs and stops is the upload
  itself. The user-data and meta-data reach the step as environment variables, which Linux caps
  at 128 KiB each: 120000 bytes or more is refused at plan. On the host the ISO is named by the
  seed (its one-time key's fingerprint): a new seed is a new file;
- `truenas_vm.vm` (UEFI, host CPU passthrough, `autostart`), its disk, NICs and seed CD-ROM;
- `stowage_truenas_vm_stop.vm`, whose destroy stops the VM before its devices go (TrueNAS refuses
  to delete a running VM's device, and `truenas_vm_power`'s destroy leaves it running): the stowage
  provider does it through TrueNAS's API, with no installer, whatever release made the VM, reading
  `TRUENAS_ENDPOINT` (or `TRUENAS_URL`) and `TRUENAS_API_KEY` as `truenas/truenas` does, at the
  destroy alone, and `TRUENAS_INSECURE_SKIP_VERIFY` from the environment, not from `insecure`
  (export it for a self-signed certificate). A VM stopped or gone already is left as
  it is; one it cannot stop fails the destroy, naming its state, and its devices stay (stop it on
  TrueNAS, then destroy again). A box made by an earlier version of this module gains it at its
  first apply with this one (its old stop step is dropped without running): make that apply on
  its own, before any restore or removal, which needs the stop in state to delete the devices;
- `truenas_vm_power.vm`, restarted when the disk, size, a NIC or the seed changes.

**Power** is `truenas_vm_power`'s `running` (`box.server`) and the install's `power`, as on
Scaleway, the first boot and the order of a power-off included (its record made after the image,
the seed ISO, the VM and its devices, before its first start: an apply refused or failed before
then leaves none, and its retry is a first boot still; one that fails at the first start, after
the record, is retried as on Scaleway, with `power = "on"` or `-replace` of
`<self_address>.terraform_data.first_boot[0]`). `autostart` stays true, so a power
change touches nothing but `truenas_vm_power` and the install's `power`: a VM powered off starts
again when the host reboots, while the install still records `off`, and the next apply stops it.

**`box.remake`** holds everything made for the VM but the staging dataset: the power, the
first-boot record, the zvol and its image step, the seed ISO step, the VM, its disk, NIC and seed
devices, the stop step; then `remake_extra`, and the core's install, seed and disk directory. The
record of the NICs' bridges and MACs (`terraform_data.nics_made`) is kept: a restore makes the VM
on the same bridges, with the same MACs. A
restore replaces them all, so its plan destroys nothing outside `box.remake`, and the VM comes
back at the same address with the same MACs.

### Inputs (`modules/truenas`)

The core's release and install inputs as in `modules/scaleway` (from `installer` to
`allow_metered`), and `self_address`, `make`, `power`, `gate`, `remake_extra` likewise. Its own:

| Input | Type | Default | Meaning |
|---|---|---|---|
| `name` | string | required | letters, digits and `-`, a letter or digit first and last, 1 to 50; the TrueNAS VM takes it without its dashes (TrueNAS takes letters and digits alone); a second box on the host needs a name of its own once dashes are removed and lower-cased (`a-b`, `ab` and `AB` share a zvol), its zvol and staging dataset that lower-cased, its default hostname the name lower-cased, dashes kept |
| `hostname` | string | `name`, lower-cased | the VM's host name, fixed at its first boot |
| `description` | string | `""` | the VM's description |
| `pool`, `parent_dataset` | string | required | where the zvol and staging dataset are made; the parent must exist |
| `address` | string | required | the static IPv4 address with its prefix (`192.0.2.10/24`) |
| `gateway` | string | required | its gateway |
| `dns` | list(string) | required | one server at least |
| `attach` | string | required | the primary NIC's bridge or interface |
| `primary_role` | string | null | the release's role for the primary NIC |
| `extra_nics` | map(object) | `{}` | role → `{attach, address}` (address with prefix, or null) |
| `macs` | map(string) | `{}` | role → MAC (lower case); others derived |
| `cpus`, `memory_mib`, `disk_gib` | number | null | the size; null: the release's |
| `disk_dir` | string | `~/.cache/terraform-stowage-vm/disks` | where the release's disk is written (GBs) |
| `insecure` | bool | false | the host's certificate is self-signed (the create's steps; the stop before a destroy reads `TRUENAS_INSECURE_SKIP_VERIFY=1` from the environment instead: export it too) |
| `force_destroy` | bool | true | a destroy deletes the zvol and staging dataset with their snapshots |
| `ipv6` | bool | false | IPv6 on in the seed (SLAAC) |
| `stack_ipv6` | bool | null | IPv6 on the stack's network apart from the VM's link (null: follows `ipv6`); `true` with `ipv6 = false` serves overlay clients by their own IPv6 address; Stowage 0.67.0 or later; read when the box is made, a change later refused (as `ipv6`'s) |
| `timezone` | string | null | the VM's IANA time zone; null: UTC |

### Outputs (`modules/truenas`)

| Output | Meaning |
|---|---|
| `box` | the contract's box |
| `address` | the VM's IPv4 address, without its prefix |
| `macs` | role → MAC |
| `project` | as on Scaleway |
| `vm_id`, `zvol`, `seed_id`, `install_id` | null while reserved |
| `install_power` | as on Scaleway |

## `modules/vsphere`

One box on VMware vSphere, made with `vmware/vsphere` 2.18.0 through vCenter (an OVA deployment
needs it; a lone ESXi host is not enough), and its power with `norvexlabs/stowage` 0.24.0's
`stowage_vm_power`. **Tested offline only**: `tofu test` under mocked providers. It is not proven
on a live vCenter yet: not made, powered off and on, remade by `-replace` or destroyed for real.

**The machine running OpenTofu reaches vCenter and the ESXi host.** `vmware/vsphere` uploads the
OVA's disk straight to the ESXi host (the deployment's NFC lease URL names the host, not
vCenter): that machine must reach `esxi_host` on port 443, and the host's certificate is checked
as vCenter's is (`VSPHERE_ALLOW_UNVERIFIED_SSL` covers both).

**The address is given**, as on TrueNAS: `address` is the VM's static IPv4 address with its
prefix, on the network its primary NIC attaches to (`network`, a port group), with `gateway` and
`dns`. Keep it out of every DHCP pool. The seed configures it, so a restore keeps it. Reserved
(`make = false`) makes nothing and reads nothing from vCenter; `box.address` is that address.

**Power** (`power = "on" | "off"`) is `stowage_vm_power`'s `power` (`box.server`,
`<self_address>.stowage_vm_power.vm[0]`) and the install's `power`, as on Scaleway, the first boot
(a create, a restore: the VM runs whatever `power` says, and the install records `on`; its record
made after the VM, before its first start, so an apply refused or failed before the VM is made
leaves none; one that fails after the record, at the first start, is retried as on Scaleway, with
`power = "on"` or `-replace` of `<self_address>.terraform_data.first_boot[0]`) and the
order of a power-off included: the VM is powered off before the install records `off`.
`vmware/vsphere` cannot power a VM off (`vsphere_virtual_machine`'s `power_state` is read-only),
so the stowage provider powers it itself through vCenter's REST API (vCenter 7.0 Update 2 or
later), with no installer ([`stowage_vm_power`](https://github.com/norvexlabs/terraform-provider-stowage/blob/main/docs/resources/vm_power.md)),
reading the `VSPHERE_*` variables of its environment as `vmware/vsphere` does, at every create,
refresh and power change: they are needed for every plan, not only for `vmware/vsphere` (the
account needs `VirtualMachine.Interact.PowerOn` and `.PowerOff` on the VM):
- off asks the guest to shut down through VMware Tools (the OS bundle runs `open-vm-tools`) and
  forces the VM off after `shutdown_timeout` (default `5m`), when Tools do not run, or when it is
  suspended; `force_off = false` fails that apply instead, the VM left as it is. On starts it (or
  resumes it). Each run is bounded by `power_timeout` (`stowage_vm_power`'s `timeouts.create` and
  `.update`; null: the provider's 10m), which must exceed `shutdown_timeout` by a minute at least
  (the provider refuses it at plan otherwise, naming `timeouts`: give `power_timeout`). With the
  default, `shutdown_timeout` is 9m at most;
- a power change updates `stowage_vm_power` in place and the install's `power`, nothing else,
  nothing unknown in the plan; a VM powered on or off in vCenter by hand is brought back to
  `power` by the next refreshing apply;
- the power is the stowage provider's own, through vCenter's REST API (`VSPHERE_SERVER`,
  `VSPHERE_USER`, `VSPHERE_PASSWORD` and `VSPHERE_ALLOW_UNVERIFIED_SSL`, as `vmware/vsphere` reads
  them): no installer runs, so a VM of any release is powered the same way, and nothing about it
  depends on the release that made it;
- **a change of the VM while it is off boots it.** `vmware/vsphere`'s update of the VM (any setting
  or device it writes: the size, the description, the CD-ROM, a setting changed in vCenter that a
  refreshing apply undoes, …) powers the VM on once it has reconfigured it. Any planned update or
  replacement of the VM therefore makes `stowage_vm_power` again in the same apply, after the VM's
  change (`replace_triggered_by`): its delete runs nothing, and its create sets the power asked, so
  a VM off is powered off again (its guest, booting, waited for until VMware Tools take the
  shutdown, within `shutdown_timeout`). The install records `off` throughout and never reaches the
  VM. Prefer changing the VM while it is on. A power plan never changes the VM, so it updates
  `stowage_vm_power` in place. That replacement deletes the power first (it runs nothing), then
  makes it: a make that fails (`force_off = false` and a guest slower than `shutdown_timeout`,
  `power_timeout` run out, vCenter unreachable) leaves no `stowage_vm_power` in state, so
  `box.server` names nothing, and a power plan, which would make it, is refused by stowage-deploy.
  A full apply makes it again (stowage-deploy's `reconfigure`, or `tofu apply`), with the power
  asked;
- a destroy of `stowage_vm_power` runs nothing: the VM's own destroy powers it off (vSphere's
  `shutdown_wait_timeout`, then `force_power_off`).

**A box made by an earlier version of this module** (whose power stayed on) gains, at its first
apply with this one, `stowage_vm_power` and the first-boot record, made by that
apply; its `box.server` becomes the power. The new first-boot record makes that apply a first boot:
the VM is powered on, and the install records `on`, whatever `power` says. Apply it once with
`power = "on"` before any power plan.

**NICs**, as on TrueNAS, by role: the primary NIC on `network`; each `extra_nics` role on its own
`network`, with a static address or none; `primary_role` names the primary's role, and
`extra_nics` needs it. Each NIC's MAC is static (`use_static_mac`), in vSphere's range for static
MACs, `00:50:56:00:00:00` to `00:50:56:3f:ff:ff`: `macs[<role>]` when given (lower case, in that
range: a MAC vCenter generated is outside it, and is refused), else derived from `address` and the
role: `00:50:56:`, then the first three bytes of `sha256("<address>/<role>")`, the first of them
under `0x40`, the same on every plan and machine. A derived MAC has 22 bits: on a port group many
boxes share, give `macs`. The same refusals as on TrueNAS: `extra_nics` without `primary_role`, a
MAC for a role that is neither, two roles sharing a MAC (given, or a given one equal to another
role's derived one), an extra NIC with the primary's role, an address that is not IPv4 with its
prefix. The seed is made once, so a role, MAC, network, `address`, `gateway`, `dns` or `hostname`
changed after the VM is made is refused at plan, naming the remedy. A port of the VM's LAN on the
network of a NIC outside that LAN is refused as on TrueNAS, before the VM is made, `network` in
place of `attach`: the networks are compared by vCenter's id, so a name and an inventory path of
one network are told; two port groups on one VLAN are not.

**Size.** `cpus` and `memory_mib` default to the release's recommended, `disk_gib` (a whole number)
to the seed's `disk_file.disk_gib`. Under the release's least (its `min`; the disk its `os_gib`
plus the app's `min`, never under the OVA's capacity, `image_gib`) the plan is refused; under its
recommended, a warning (`check.size`). The disk grows in place with `disk_gib`; vSphere refuses a
smaller one.

**What is made** (all after the seed, which waits for `gate`):

- the seed's disk, the release's OVA, written into `disk_dir` on this machine (a seed whose
  `disk_file` is not an OVA is refused at plan);
- the NoCloud seed ISO (`terraform_data.seed`, through `seed-iso.sh`; `xorriso` on this machine),
  built from the seed's `user_data` and `meta_data` into `seed_dir` (the file 0600, the
  directory made 0700), named `seed-<16 hex>.iso` after the seed's id (its one-time key's
  fingerprint) alone, so a new seed is a new file and nothing else renames it. `vsphere_file` uploads a local file, so the ISO, which
  holds the one-time host key's private half, is on this machine's disk from its build until the
  upload: `terraform_data.seed_uploaded` removes it right after, and a destroy of the build step
  removes it too (an apply that failed before the upload leaves it there, in `seed_dir`). The
  step keeps the path it built the ISO at: a later `seed_dir` changes neither what is uploaded nor
  what is removed. A failed upload is retried from the machine that built the ISO; from another
  machine (or container), whose `seed_dir` does not hold it, apply with
  `-replace=<self_address>.terraform_data.seed[0]`, which builds, uploads and removes it again. The
  user-data and meta-data reach the step as environment variables: 120000 bytes or more is refused
  at plan, as on TrueNAS;
- `vsphere_file.seed`, the ISO on `datastore` under `stowage/` (made if missing and never deleted:
  `vsphere_file` deletes no directory). Its local path is ignored after the upload (a new
  `seed_dir` changes nothing made). It is uploaded again only with a new build: an ISO deleted from the datastore by hand fails the next apply's
  upload (its local copy is gone), and `apply -replace=<self_address>.terraform_data.seed[0]`
  builds and uploads it again. That rebuild deletes the datastore's ISO before uploading the new
  one: on a box whose VM is made, with the ISO on its CD-ROM, it is not proven on a live vCenter
  (like the whole module); use it on a box whose VM is not made yet (a failed first upload);
- the state holds two absolute paths of the machine that made the box, as the provider needs one
  at the create: `vsphere_file.seed`'s `source_file` and the VM's `ovf_deploy.local_ovf_path`.
  Both are ignored after the create (`ignore_changes`), so another machine's plan shows no change;
- `vsphere_virtual_machine.vm`: deployed from the OVA (`ovf_deploy`, thin disks, the OVA's network
  `VM Network` mapped to `network`) through `esxi_host` into `cluster`'s resource pool (null:
  `esxi_host`'s), on `datastore`, in `folder`, with what the OVA declares kept (guest
  `other4xLinux64Guest`, one SATA controller, EFI); its disk `disk0` grown to the size, its NICs,
  and the ISO on its CD-ROM. The OVA, the host and the datastore are read at the deployment
  alone (`ignore_changes`): a later release is an upgrade of the VM, and DRS or Storage DRS may
  move it. No guest-network waiter runs: the install waits for the first boot over SSH.

**`box.remake`** holds the power, the first-boot record (`terraform_data.first_boot`), the VM,
the ISO's build, its upload and its local removal, then `remake_extra`, and the core's install,
seed and disk directory. The record of the NICs' networks and MACs (`terraform_data.nics_made`)
is kept: a restore makes the VM on the same networks, with the same MACs, at the same address.

### Inputs (`modules/vsphere`)

The core's release and install inputs as in `modules/scaleway` (from `installer` to
`allow_metered`), and `self_address`, `make`, `power`, `gate`, `remake_extra`
likewise. Its own:

| Input | Type | Default | Meaning |
|---|---|---|---|
| `name` | string | required | the VM's name in vCenter: letters, digits and `-`, 1 to 63 |
| `hostname` | string | `name`, lower-cased | the VM's host name, fixed at its first boot |
| `description` | string | `""` | the VM's annotation |
| `datacenter` | string | required | the datacenter |
| `cluster` | string | null | the compute cluster whose resource pool the VM runs in; null: `esxi_host`'s |
| `esxi_host` | string | required | the ESXi host the OVA is deployed through |
| `datastore` | string | required | the datastore of the disk and the seed ISO |
| `folder` | string | null | the VM folder; null: the datacenter's root |
| `network` | string | required | the primary NIC's port group |
| `address` | string | required | the static IPv4 address with its prefix (`192.0.2.10/24`) |
| `gateway` | string | required | its gateway |
| `dns` | list(string) | required | one server at least |
| `primary_role` | string | null | the release's role for the primary NIC |
| `extra_nics` | map(object) | `{}` | role → `{network, address}` (address with prefix, or null) |
| `macs` | map(string) | `{}` | role → MAC (lower case, `00:50:56:00:00:00` to `00:50:56:3f:ff:ff`); others derived |
| `cpus`, `memory_mib`, `disk_gib` | number | null | the size; null: the release's |
| `disk_dir` | string | `~/.cache/terraform-stowage-vm/disks` | where the release's OVA is written (GBs) |
| `seed_dir` | string | `~/.cache/terraform-stowage-vm/seeds` | where the seed ISO is built, until its upload; read at the build alone |
| `shutdown_timeout` | string | `"5m"` | how long the guest's shutdown may take at power off before the VM is forced off: a Go duration past zero (`90s`, `5m`), a minute under `power_timeout` at least (9m at most with its default) |
| `force_off` | bool | true | power off forces the VM off when its shutdown runs out of time, Tools do not run or it is suspended; false: that apply fails instead |
| `power_timeout` | string | null | how long a power run may take (`timeouts.create`, `.update`), a Go duration at least a minute past `shutdown_timeout`; null: the provider's, 10m |
| `ipv6` | bool | false | IPv6 on in the seed (SLAAC) |
| `stack_ipv6` | bool | null | IPv6 on the stack's network apart from the VM's link (null: follows `ipv6`); `true` with `ipv6 = false` serves overlay clients by their own IPv6 address; Stowage 0.67.0 or later; read when the box is made, a change later refused (as `ipv6`'s) |
| `timezone` | string | null | the VM's IANA time zone; null: UTC |

### Outputs (`modules/vsphere`)

| Output | Meaning |
|---|---|
| `box` | the contract's box |
| `address` | the VM's IPv4 address, without its prefix |
| `macs` | role → MAC |
| `vm_id` | the VM's UUID (null while reserved) |
| `seed_file` | the seed ISO's path on the datastore (null while reserved) |
| `project` | as on Scaleway |
| `seed_id`, `install_id` | null while reserved |
| `install_power` | as on Scaleway |

## The provider

- **One install** carries a kit (`kit`), given material (`given`) or neither: the provider refuses
  a kit beside given material once both are known (provider 0.14.0; 0.13.0 refuses them whenever
  either is unknown, as a module's inputs are under `tofu validate`, so this module needs 0.14.0 or later).
- **No installer outlives the create**: the seed's `ctl_path` (the creating release's installer on
  this machine) runs `vm truenas import-image|seed` at the create alone; the power
  (`stowage_vm_power`) and the stop before a destroy (`stowage_truenas_vm_stop`) are the provider's
  own, through the hypervisor's API, whatever release the box runs.
- **`ssh_allow`** is always `ssh_sources`. An OS without the ssh-allow verb
  is the provider's to answer
  ([`stowage_vm_install`'s `ssh_allow`](https://github.com/norvexlabs/terraform-provider-stowage/blob/main/docs/resources/vm_install.md)):
  it warns (0.14.0; 0.13.0 failed the apply), and sets them once the VM runs a release that has
  the verb.
- **`private_key_file`** is left out, for the provider's own (provider 0.24.0 and later), which no
  state holds. The provider passes it to `ssh -i`, and OpenSSH expands a leading `~` in it (the
  provider's own key check reads `~/` as the home directory too).
- **The VM's host key** is pinned on P-384 (provider 0.18.0 and later): a new box by its seed, an existing
  box's older pin moved at its next apply with a change. A `version` rolled back to a release whose
  OS was built before Stowage 0.56.0 serves no P-384 key: the apply waits out its timeout, and the
  provider's CHANGELOG gives the recovery (`known_hosts_line` set to the VM's ed25519 line, then
  `tofu state rm` and `tofu import`). **Not proven live yet**: a first install pinned on P-384 and
  an existing box's pin moved are applied under mocks alone.

## Not here

- **DNS records**: made by the root from `address` and `address6`.
- **A product's own logic**: an administrator password's seal, a VPN's enrollment, a product's create
  gate. The modules take the gate generically (`gate`, `remake_extra`).
- **Choosing the image from the seed at plan**: `bucket` decides between registering and the
  published image.
- **Static addressing and secondary NICs on Scaleway**: it takes one NIC by DHCP.
- **Other clouds**: libvirt comes when a sample needs it.

## Limits

- A made box reads its instance type and, with a published image, that image from Scaleway at
  every plan. A type at its end of service is still listed (`end_of_service`). A type, or a
  published image, that Scaleway removes from its API altogether fails the plan. Give `image_id`
  for an image that may go.

## Releasing

`make push REPO=<host>/<repository> TAG=<version>` publishes the module package: `make package`
copies from HEAD what a deployment uses (`main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`,
`modules/`, `README.md`, `LICENSE`, `CHANGELOG.md`; never `tests/` or `examples/`) under
`.terraform/package`, and `stowage opentofu push` (Stowage 0.58.1 or later; `STOWAGE=<path>`)
packs it as `ship` packs a product's package and pushes it under the tag, with the Docker
configuration's login, printing `<host>/<repository>@sha256:…`. A tag holding another package is
refused, as is a tree with an uncommitted change or an untracked file under those paths: the
package is HEAD's (`git archive`). The reference printed is then signed (`cosign sign`) and given
in the release's notes.

A release is a pushed `v<x.y.z>` tag on `main` naming CHANGELOG.md's top entry, dated:
`.github/workflows/release.yml` runs `ci.yml`'s checks on the tagged tree, then pushes the package
to `ghcr.io/norvexlabs/terraform-stowage-vm:<x.y.z>` with Stowage 0.58.1's `stowage opentofu push`
(the binary checked against its release's signature), signs the reference keyless with the
workflow's identity and publishes the GitHub release naming it (the signature's record in
Sigstore's public log names this repository, the workflow, the tag and its commit), and signs
that reference again on P-384 as a blob (`package.ref`, below). A package the
workflow creates is private until a maintainer makes it public in its settings, once; the run warns
while it is not. Check a package before pinning it (cosign v3 or later):

```sh
cosign verify ghcr.io/norvexlabs/terraform-stowage-vm@sha256:… \
  --certificate-identity https://github.com/norvexlabs/terraform-stowage-vm/.github/workflows/release.yml@refs/tags/v<x.y.z> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

That signature's key is ECDSA P-256 (SHA-256): `cosign sign` signs an OCI reference with an
ephemeral P-256 key and offers no other. The release therefore also carries `package.ref`, the
reference by digest on one line, and `package.ref.sigstore.json`, its keyless signature on P-384
(SHA-384, `cosign sign-blob`), as Stowage's and stowage-deploy's release checksums are signed.
Check it, then pin the digest it holds:

```sh
cosign verify-blob package.ref --bundle package.ref.sigstore.json \
  --certificate-identity https://github.com/norvexlabs/terraform-stowage-vm/.github/workflows/release.yml@refs/tags/v<x.y.z> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
cat package.ref
```

From 0.9.1 on, GitHub also holds the package's build provenance attestation, the commit and the
workflow run that published it (checked as [SECURITY.md](SECURITY.md) says).

Inside the package, the README's links to `examples/` and `tests/` resolve only in the
repository.

## Tests

```sh
make check        # all of the below (TOFU=<path> names OpenTofu 1.13 or later; default tofu;
                  # TOFU_CLI_CONFIG=<file> is passed as TF_CLI_CONFIG_FILE, e.g. a filesystem mirror of a provider not released yet)
make fmt          # tofu fmt -check -recursive
make test         # tofu init, then tofu test: offline, mocked stowage, scaleway, truenas and vsphere providers; then tests/power-plans.sh and tests/core-inputs.sh
make validate     # each example's init -backend=false and validate, on a copy of the tree (rsync)
make steps        # tests/steps.sh: modules/truenas's seed-upload.sh, modules/vsphere's seed-iso.sh, run for real (xorriso, perl)
make package      # the module package's tree under .terraform/package (make push publishes it)
```


`make test` then runs `tests/power-plans.sh`, which reads two of
`tests/vsphere_power_plans.tftest.hcl`'s plans from `tofu test -verbose` (an assertion cannot tell
a replace from an update under mocks): the power-only plan (`-refresh=false`) must update
`stowage_vm_power.vm[0]` in place and neither update the VM nor replace anything; the plan changing
the VM while it is off must replace `stowage_vm_power.vm[0]` "due to changes in
replace_triggered_by"; and each module's first-boot record must depend on what the machine is made
from (vSphere: the VM; TrueNAS: the stop step, after the image, the seed, the VM and its devices;
Scaleway: the size gate, the registered image, the security group and the addresses), read
from its configuration, as a mocked apply cannot be refused after its plan. `tests/core-inputs.sh`
then checks, from the configuration too, that each cloud module hands the core every input they
share, of the core's type: a test reads the core's outputs alone, and OpenTofu silently drops an
attribute an object's type leaves out.

The examples' `.terraform.lock.hcl` files hold the cloud providers' checksums (linux and darwin,
amd64 and arm64). The stowage provider's are written there from its release (its zips, checked
with `gpgv` against the release key), never from a local build: 0.24.0's. A stowage release the
modules need before it is released has no block until its release writes it (`make check` runs
meanwhile with `TOFU_CLI_CONFIG` naming a filesystem mirror holding a build of it). `make validate` runs on a
copy of the tree under `.terraform/validate/` (`rsync`), so `init` never changes a tracked lock
file.

CI (`.github/workflows/ci.yml`, on every push and pull request) runs `make check` with OpenTofu
1.13.11 and the stowage provider's signed release named by its `PROVIDER_VERSION` in OpenTofu's
local mirror, its `SHA256SUMS` checked with `gpgv` against the release key alone: 0.24.0. It
runs nothing live.

The tests cover:

- the box's shape;
- reserved, then made at the same address (IPv4, then IPv6);
- made with power off but started;
- power off and on;
- a restore: the address kept, the new seed's key, no kit expected, and no kit change after;
- given material going to the one install, named in `box.remake`; a kit expected at a first
  install (`kit_version`);
- a restored backup proven by default, loaded unchecked with `restore_unrecorded` alone;
- `backup.open` and `allow_metered` given to the install, null when left out;
- a LAN's port on the network of the primary NIC or of another LAN's port refused, on TrueNAS and
  vSphere (there by another name of it too); ports on networks of their own, and two NICs of no LAN
  on one network, planned;
- `ssh_allow` always given, whatever the seed's first-boot list;
- the published image, the registered one, and `image_id`;
- tags, and the disk size against the seed's `disk_gib`;
- the firewall's ports;
- the instance type: out of stock is a warning on an existing box and refused at a resize;
- state values as given;
- the refusals: `ssh_sources` null; an export with a kit or given material; `kit_version`
  with given material;
  a port with a leading zero; a bad `self_address` or `power`; another SSH key than the seed's,
  protected or not (the same key with another comment and spacing
  holds, and a restore takes a new key).
- on TrueNAS: NICs named by role and MAC (given or derived, the same on every plan), the
  primary first; the size from the release, refused under its least and warned under its
  recommended, on both sides of the boundary; the remake list; a restore keeping the address and
  MAC; a NIC or an address changed after the seed refused; `extra_nics` without `primary_role`, a MAC for an
  unknown role or in upper case, a name with a dash and an address without its prefix refused.
  The `vm truenas` steps run for real against `tests/fixtures/fake-stow`, which refuses a step
  the module does not give the environment Stowage's step reads (the endpoint and key are
  inherited, never given). The stop holding the VM's id, made after every device
  and before the power (`tests/power-plans.sh` compares its `depends_on` with the module's devices);
  a seed with no installer for this machine, a bridge or MAC changed after the create, two roles
  sharing a MAC, an extra NIC with the primary's role, an empty `primary_role` and an IPv6 extra
  address refused.
- `tests/steps.sh`: `seed-upload.sh` uploading a NoCloud ISO (volume `cidata`, user-data, meta-data) to `SEED_PATH`; nothing of the
  seed on disk while it uploads, nor after an upload that succeeds or fails; the step's process
  the installer's, so INT, TERM, HUP and KILL stop the upload at once. Not tested: the refusal
  without `/dev/fd` (a test cannot unmount `/proc`).
- `tests/truenas_seed_size.tftest.hcl`: a user-data or meta-data of 120000 bytes refused at plan,
  one of 119999 bytes planned, and one of 120000 bytes in 60000 two-byte characters refused
  (generated literals: a test's override takes no function); `tests/vsphere_seed_size.tftest.hcl`
  the same on vSphere.
- on vSphere: the VM deployed from the seed's OVA through the host into the cluster's resource
  pool (the host's without a cluster), keeping the OVA's guest type, SATA controller and EFI; the
  size from the release, refused under its least (disk, memory) and warned under its recommended,
  on both sides of the boundary; NICs named by role and static MAC (given or derived in vSphere's
  range, the same on every plan), the primary first, each network looked up; reserved (nothing
  made or read), then made: the box, the remake list, the ISO named by the seed on the datastore
  and on the CD-ROM, built for real in `seed_dir` and removed once uploaded; a restore keeping the
  address and MACs; a NIC role, network, MAC, address, gateway, secondary address or hostname
  changed after the seed refused; made with power off but running for its install; a power-off
  and a power-on plan (`-refresh=false`) changing `stowage_vm_power`'s and the install's `power`,
  each known, the module's records and the VM's settings as they were; powered off
  and on; more cpus applied while off, the VM's power off after it (the power made again there,
  and updated in place in a power plan, `tests/power-plans.sh` checks); a reconfigure planned
  while on; a restore while off running the VM, and the apply ending it powering it off;
  the power the provider's (no installer), a seed naming no installer for this machine or whose
  capabilities do not name `vsphere-power` planned all the same;
  `power_timeout` given as the power's timeouts (`""` refused), and a 9m `shutdown_timeout` planned with the
  provider's; a disk file that is not an OVA, a fractional
  `disk_gib`, `extra_nics` without `primary_role` or with its role, an IPv6 extra address, a MAC
  for an unknown role, in upper case or shared, an empty `primary_role`, a name with an
  underscore and an address without its prefix refused. `tests/steps.sh` runs `seed-iso.sh` for
  real: a NoCloud ISO (volume `cidata`, user-data, meta-data) at `ISO`, 0600 in a directory made
  0700 with nothing else left there, replaced whole by a second build; a failed build leaving
  nothing; a relative `ISO` and no user-data refused.
- the core's static network, interfaces and time zone in the seed; DHCP without them; a network
  address in IPv6 or without its prefix refused.

Mocked providers give a resource the same values whenever it is made, so `tofu test` cannot tell
a replacement from an update. On TrueNAS, that power changes `truenas_vm_power` and the install's
`power` alone, in place (provider 0.13.0), and that a `-replace` over `remake` keeps the address
and MACs are proved live; a restore is not yet, nor anything on Scaleway or vSphere. On vSphere,
neither a no-op from an update: what a power plan changes is asserted through its values, each
known in the plan (an unknown fails the run).
