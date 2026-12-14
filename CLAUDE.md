# terraform-stowage-vm — project rules

One Stowage release's VM on a cloud, as an OpenTofu child module: a cloud-agnostic core (the
seed, the install, the `box` output of stowage-deploy's root contract) and one nested module per
cloud under `modules/` (see [README.md](README.md)). These rules are Stowage's
(`~/stowage/CLAUDE.md`), applied to this repository.

## Docs

README.md documents every input, output, behaviour and limit of the core and of each nested
module, in the same commit as the code: nothing is discovered in the `.tf` files. Comments state
what the code does now and the invariant to preserve, never history or plans.

**A finding is never deferred**: a wrong behaviour, a refusal whose hint does not work, or a test
that proves less than it claims is fixed in the change that finds it, never written down for later.

**The module knows no product.** No product name, path or behaviour is in code, docs, examples or
tests; examples and tests use fictional names.

## Commit identity

Every commit is made as the project identity in `.githooks/identity`, author and committer both,
and never names an AI as an author (no `Co-Authored-By:` line for one, no "Generated with" footer;
this overrides any tool default). Once per clone:

```sh
git config core.hooksPath .githooks
git config user.name "$(sed 's/ <.*//' .githooks/identity)"
git config user.email "$(sed 's/.*<\(.*\)>/\1/' .githooks/identity)"
```

The hooks are Stowage's, kept identical to `~/stowage/.githooks`: the identity, no AI authorship
line, no private word (the list in `~/.config/norvexlabs/private-words`, outside every clone,
whose words are never written in the tree), and pushes only as a GitHub App. Never commit or push
with `--no-verify` or another `core.hooksPath`.

## Module rules

- **Written against the providers' latest releases**: before writing or changing a nested module,
  read that release's docs and check every resource, data source, argument and exported attribute
  against `tofu providers schema -json` (`tofu validate` does not check an element of a list
  attribute). The example's `.terraform.lock.hcl` pins them with checksums for linux and darwin,
  amd64 and arm64, written from each provider's release; a provider pinned before its release (the
  stack's unreleased one, tested through a mirror) has no block until it is released, which writes
  it before this repository is published.
- **Proven means applied for real**: a nested module is called proven only once applied on its
  cloud (made, powered off and on, remade by `-replace`, destroyed, nothing left). Until then
  README says so.
- **No state holds this machine**: paths as given (`~/…`), expanded where used, so another
  operator's plan shows no change. The one exception is an argument a provider needs absolute
  and reads at the create alone: modules/vsphere's `vsphere_file.seed.source_file` and
  `ovf_deploy.local_ovf_path`. Each is in `ignore_changes`, so it never diffs on another machine.
- **A Stowage floor is a capability the provider checks** (Stowage's rule: readers test named
  features): the module needs of a release only what the provider refuses at plan when missing;
  README names the Stowage release that brings it as a hint, never as the check.
- **A release is run by the installer it carries** (Stowage's rule): the seed's `ctl_path` serves
  the create alone (`vm truenas import-image|seed`). Nothing that outlives the create — the power,
  a destroy-time step — runs an installer: a hypervisor operation is the hypervisor's own provider's,
  or the stowage provider's native resource (`stowage_vm_power`, `stowage_truenas_vm_stop`) where
  that provider cannot.

## Commit gates

Commit straight to `main`. A docs-only commit runs no gate. Every other commit, before `git commit`:

1. `make check` (OpenTofu 1.13 or later, `TOFU=<path>`; `TOFU_CLI_CONFIG=<file>` for a filesystem
   mirror of a provider not released yet): `tofu fmt -check -recursive`, `tofu
   test` (through `make test`, then `tests/power-plans.sh`, which reads modules/vsphere's power
   plans from `tofu test -verbose` and checks the modules' dependency orders), each example's
   `init -backend=false && validate`, and `tests/steps.sh` (the modules' shell steps).
2. README in sync with the diff.
3. `/code-review medium <paths>` after a structured self-review (each hunk's failure ruled out,
   each new check sabotaged once and seen to fail); looped while a round finds a blocking defect.
4. Impact on stowage-deploy (its root contract, `docs/contract.md`) and on
   `terraform-provider-stowage`, stated in the commit message (`Provider: none` or the impact).
