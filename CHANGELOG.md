# Changelog

The modules' releases. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions
follow [SemVer](https://semver.org/).

## [0.11.0] - 2026-12-30

### Changed

- **The root gives the SSH key to the provider; the modules no longer give it to the install.** Add
  `private_key_file = var.ssh_key_file` to the root's `provider "stowage"` block, or set
  `STOWAGE_PRIVATE_KEY_FILE` (stowage-deploy 0.13.0 and later does). With neither, an install is logged in with
  ssh's agent and default keys, and fails if the box's key is not among them. A root whose boxes have
  different `ssh_key_file`s needs one aliased `stowage` provider for each key.
  Under stowage-deploy 0.12.0 or earlier, the root needs the provider's block, and a box made before
  needs one `reconfigure` or `upgrade` before its next `stop` or `start`, which refuse until then. State then holds no
  key path, and each operator's run uses its own. An existing box's path is taken out in place by
  the next apply, nothing run on the VM (`-refresh=false` once, when it is another machine's).
  `ssh_key_file` stays required: its `.pub` is the seed's key.
- Making a box again with another SSH key needs `-refresh=false`, whether the old private key is there or
  not: a refresh would log in to the VM as it is with the new key. Give the new key to the
  provider too, which logs in with it. The refusal of another key says both.
- The modules need provider 0.24.0 (`~> 0.24.0`): bump a root's constraint and lock to 0.24.0.

## [0.10.0] - 2026-12-30

### Added

- `restore_unrecorded` (default false), on the root and each cloud module: loads a restore's backup
  unchecked when nothing proves it.
- `backup.open`: the app may change the backups' destination, recipients and retention too
  (`true`), or not (`false`). Left out, the install's is kept. It needs a release built by Stowage
  0.77.0 or later.
- `allow_metered` (default null): `true` lets an upgrade, and a plan's dry run of it, run while the
  VM's uplink in use is metered. It needs an OS built by Stowage 0.77.0 or later.
- On TrueNAS and vSphere, a port of the VM's LAN attached to the same network as a NIC outside that
  LAN is refused before the VM is made: the VM would lease addresses there.

### Changed

- The modules need provider 0.23.0 (`~> 0.23.0`): bump a root's constraint and lock to 0.23.0.
- **A restore no longer loads its backup unchecked.** From Stowage 0.74.0 a backup's seal proves it
  to a box made from an export holding `STOWAGE_BACKUP_KEY`. To restore a backup taken by an earlier
  release, or with an export it wrote, give `restore_unrecorded = true` with `restore_object`, and
  only for a backup you made. Without it, the apply ends with the warning `Restoring <object> failed` and the
  box waits for its data: apply again with `restore_unrecorded = true`, without `-replace`.
  To need it no more, upgrade the box, then take a new `secrets export` and a new backup.
- A root that still gives `restore_object` on a box already restored plans one change of the
  install's `restore`, recorded with a warning: nothing is restored again.

## [0.9.1] - 2026-12-29

### Added

- The module package has a build provenance attestation on GitHub, which names the commit and the
  workflow run that published it: `gh attestation verify`, as SECURITY.md says.

### Changed

- The examples pin provider 0.22.1. The modules still take any 0.22 release.

## [0.9.0] - 2026-12-26

### Added

- `release_public_key_files` takes the identity of the GitHub release workflow a product signs with
  (a JSON file, Stowage 0.76.0), beside public keys.

### Changed

- The modules need provider 0.22.0 (`~> 0.22.0`): bump a root's constraint and lock to 0.22.0.
  Its plan of a destroy says whether the VM can be made again, for a VM on Stowage 0.76.0 or later.

## [0.8.0] - 2026-12-17

### Changed

- The modules need provider 0.21.0 (`~> 0.21.0`): bump a root's constraint and lock to 0.21.0.
  It runs the release a box pins even once that release's channel has a later one; on Stowage
  0.73.0 or later, provider 0.20.0 fails there.

## [0.7.0] - 2026-12-15

### Added

- `stack_ipv6` on the root and on `modules/truenas`, `modules/vsphere` and `modules/scaleway`:
  IPv6 on the stack's network apart from the VM's link (the seed's `stack_ipv6`; null follows
  `ipv6`, as before). On Scaleway, `ipv6 = false, stack_ipv6 = true` is a box reached over an
  overlay (a mesh VPN): no IPv6 prefix reserved, and the front serves the overlay's clients by
  their own IPv6 address. It needs a release built by Stowage 0.67.0 or later.

### Changed

- A changed `ipv6` or `stack_ipv6` on a box already made is refused at plan, naming the box's
  values and that a restore makes the box again with new ones: the seed is read only when the box
  is made, so the change was silently dropped before.
- The modules need provider 0.20.0 (`~> 0.20.0`): bump a root's constraint and lock to 0.20.0
  with the module.

## [0.6.0] - 2026-12-15

### Changed

- The modules need provider 0.19.0 (`~> 0.19.0`), whose release binaries are audited before they
  are published; nothing else changes. A root pinning the provider exactly moves its pin and
  lock to 0.19.0 with the module.

## [0.5.0] - 2026-12-11

### Changed

- The modules need provider 0.18.0 (`~> 0.18.0`) and a box's release built by Stowage 0.64.0 or
  later: the provider pins the VM by its P-384 host key, from the seed's typed host keys. A root
  pinning the provider exactly moves its pin and lock to 0.18.0 with the module; an existing box's
  pin moves to P-384 on its next apply with a change (provider 0.18.0's CHANGELOG). A box on an
  older release is upgraded before it is made again (a restore's new seed is refused otherwise); a
  `version` rolled back to a release whose OS predates Stowage 0.56.0 serves no P-384 key, and the
  provider's CHANGELOG gives the recovery.

### Added

- A release also carries `package.ref`, the package's reference by digest, and
  `package.ref.sigstore.json`, its keyless signature on P-384 (SHA-384) beside the P-256 one
  `cosign sign` makes: `cosign verify-blob` checks it (README, Releasing).

## [0.4.0] - 2026-12-10

### Changed

- The modules need provider 0.17.0 (`~> 0.17.0`): a root pinning the provider exactly moves its pin
  and lock to 0.17.0 with the module.
- modules/vsphere's power is the provider's own, through vCenter's API (the `VSPHERE_*` variables
  `vmware/vsphere` reads): no installer runs, so a box of any release is powered, its seed's
  capabilities no longer checked. Every plan's refresh now reads the power through vCenter
  (`VSPHERE_*` exported where OpenTofu runs, vCenter 7.0 Update 2 or later). The first plan with
  this version updates `stowage_vm_power` in place (its `ctl_path` taken out): it changes nothing
  on the VM when the refresh reads `power`, and brings the VM to `power` when vCenter reports
  otherwise (the VM powered by hand).
- modules/truenas stops its VM before a destroy deletes its devices through the provider's
  `stowage_truenas_vm_stop` (TrueNAS's API, the `TRUENAS_*` variables), with no installer:
  a destroy no longer needs the release's installer on the machine running it, nor
  `TRUENAS_VM_STOPPED`. The first plan with this version destroys the stop step it replaces
  without running it (OpenTofu runs no provisioner of a block taken out of the configuration) and
  makes `stowage_truenas_vm_stop`, the VM left running. `box.remake` names it in the step's place.
  Apply that first plan on its own: a restore or a removal in the same apply has no stop in state
  yet, so TrueNAS would refuse to delete the running VM's devices. The destroy reads
  `TRUENAS_ENDPOINT` (or `TRUENAS_URL`), `TRUENAS_API_KEY` and `TRUENAS_INSECURE_SKIP_VERIFY` from
  the environment: `insecure` (the module's and `truenas/truenas`'s) no longer reaches the stop, so
  a self-signed host needs `TRUENAS_INSECURE_SKIP_VERIFY=1` (or `TRUENAS_CA_CERT`) exported, and a
  root giving the endpoint and key to `truenas/truenas` as arguments exports them too.

### Removed

- modules/vsphere's `power_ctl_path`: the power runs no installer. A root still giving it fails
  at plan (an unknown argument): remove it.

## [0.3.0] - 2026-12-08

### Added

- modules/vsphere powers its VM off and on (`power = "off"` was refused): through provider
  0.16.0's `stowage_vm_power`, which runs `<short>-stow vm vsphere power` on the machine running
  OpenTofu with an installer of a release built by Stowage 0.61.0 or later (the seed's, or
  `power_ctl_path`), the guest shut down through VMware Tools and forced off after
  `shutdown_timeout` (`force_off`), each run bounded by `power_timeout`. A power change updates the
  power and the install's power alone; `box.server` is now `<self_address>.stowage_vm_power.vm[0]`,
  and `box.remake` holds it and the first-boot record. A change of the VM while it is off boots it
  (vSphere's update powers it on), and the same apply powers it off again (the power is made again
  after the VM's change): change the VM while it is on. A seed of a release built by an earlier
  Stowage (its capabilities without `vsphere-power`) is refused unless `power_ctl_path` is given.
- The core's `seed` output gives the seed's `capabilities`.

### Changed

- The modules need provider 0.16.0 (`~> 0.16.0`): a root pinning the provider exactly moves its pin
  and lock to 0.16.0 with the module. A restore a create left pending is retried before an
  upgrade, rollback or NIC attach of the same apply (since 0.15.1).
- Upgrading a vSphere box made by an earlier version: its first apply with this one makes its
  power and powers the VM on (the install records `on`); apply it with `power = "on"` before any
  power plan, giving `power_ctl_path` when the box's seed is a release built by a Stowage before
  0.61.0 (README, modules/vsphere).
- A box whose release's readiness hangs on its data is made again from its export only from a
  release built with Stowage 0.59.2 or later (README, Restore). Releases built with Stowage
  0.59.2 also no longer leave a VM's first boot in its recovery system; a VM left there is made
  again from such a release (the modules change nothing for it).
- README, modules/vsphere: the machine running OpenTofu reaches the ESXi host on port 443 too (the
  OVA's disk is uploaded to it directly), its certificate checked as vCenter's.

### Fixed

- A first apply refused or failed before the machine was made (a size out of stock at the size
  gate, an image upload, a seed with no installer for this machine, …) left its first-boot record,
  so its retry was no first boot: with `power = "off"`, the install was then refused. On TrueNAS
  and vSphere the record is now made after the VM, before its first start; on Scaleway just before
  the server (its state reads the record), so a failed create of the server itself (out of stock
  after the size gate, a quota) still leaves it. README names the retry of a first apply that
  failed after the record: `power = "on"`, or `-replace` of `<self_address>.terraform_data.first_boot[0]`.

## [0.2.1] - 2026-12-06

### Changed

- The modules need provider 0.15.0 (`~> 0.15.0`): a restore of a `byo` box (`tls = "byo"`) is
  planned, its export bringing the certificate (an export from a release built with Stowage 0.59.0
  or later).

### Fixed

- modules/scaleway registers a release's disk with any `tags`: with tags, each tag of the uploaded
  disk object has the value `true` (Object Storage refused a tag without a value); with none, no
  resource is sent an empty tag list (the Scaleway provider read it back as null, failing the
  apply after the snapshot was made).

## [0.2.0] - 2026-12-05

### Added

- Each cloud module's `project` output: the release's project name, as its seed gives it; the
  core's `seed` output carries it as `name`.

### Changed

- modules/truenas takes a `name` with dashes (a stack's slug): the TrueNAS VM, its zvol and its
  staging dataset are named without them; its default hostname keeps them.
- One default disk directory everywhere, `~/.cache/terraform-stowage-vm/disks` (Scaleway and the
  examples said `~/.cache/stowage-vm/disks`). A box made with the old default plans its recorded
  disk directory updated in place, once: nothing else changes, and a remake writes into the new
  one.

### Removed

- The `known_hosts_line` input: the seed cannot be imported, so a VM made elsewhere was never
  taken over by these modules; a box is made by them, or made again by a restore.

## [0.1.0] - 2026-12-05

### Added

- Published as a signed OpenTofu module package, `ghcr.io/norvexlabs/terraform-stowage-vm`,
  pinned by digest: each release's notes name its reference and how to verify its signature.
- One Stowage release as one VM, a box, output in the shape stowage-deploy's root contract (v1)
  reads: a cloud-agnostic core (the seed, the install kept over SSH, the `box` output) and one
  module per cloud.
- Scaleway: reserved addresses, the release's image (published, registered from its disk, or
  given), a security group from the release's firewall, the server; reserved boxes before they
  are made. Not yet applied on Scaleway.
- TrueNAS SCALE 25.04 or later: a given static address, the zvol written from the release's disk,
  the VM with its NICs named by role and MAC, the seed's ISO, the stop before a destroy. Applied
  live before the single install, `ssh_allow` always given and the stop step's installer by digest
  (made, powered off and on, made again over `remake`, destroyed); the live proof is run again
  before this release. A restore is not yet proved live.
- VMware vSphere through vCenter: a given static address, the VM deployed from the release's OVA
  with its disk grown, its NICs named by role and static MAC, the seed's ISO uploaded to the
  datastore on its CD-ROM and removed from this machine once uploaded; its power stays on
  (`power = "off"` refused: the vSphere provider declares none). Tested offline only, not yet
  applied on vCenter.
- Power on and off (`power`), recorded by the install, so that a stopped VM is planned without
  being reached.
- A restore: `apply -replace` over `box.remake` with the box's secrets export, the addresses kept.
- An SSH key other than the one the box's seed authorized is refused at plan, naming the way on.
- The first install takes a kit, given material or neither.
- SSH's sources (`ssh_sources`) are given to the install, which keeps them on the VM.
- The stop before a TrueNAS destroy finds the release's installer by the seed's installer digest,
  the same in every operator's state.
- The documentation opens with the stack's four layers, the same text and picture as Stowage's,
  checked against it.
- CI checks formatting, the offline tests, each example and the shell steps, with the provider's
  signed release checked before use.
