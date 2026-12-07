# Changelog

The modules' releases. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions
follow [SemVer](https://semver.org/).

## [0.2.2]

### Changed

- The modules need provider 0.15.1 (`~> 0.15.1`): a root pinning the provider exactly moves its pin
  and lock to 0.15.1 with the module. A restore a create left pending is retried before an
  upgrade, rollback or NIC attach of the same apply.
- A box whose release's readiness hangs on its data is made again from its export only from a
  release built with Stowage 0.59.2 or later (README, Restore). Releases built with Stowage
  0.59.2 also no longer leave a VM's first boot in its recovery system; a VM left there is made
  again from such a release (the modules change nothing for it).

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
