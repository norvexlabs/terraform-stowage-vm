# Security policy

## Reporting a vulnerability

Report a vulnerability privately, through this repository's **Security** tab → **Report a
vulnerability**. Never report one in a public issue, discussion or pull request.

A useful report gives:

- the release you tested;
- what an attacker needs, and what they gain;
- the steps to reproduce it.

We acknowledge the report and agree a disclosure date with you. Once a fixed release is out, we
publish a security advisory that credits you, unless you ask us not to.

## Supported versions

The module is released continuously, with no long-term support line. A security fix ships, free of
charge, in a new release; earlier releases are not patched. Use the latest release.

## Verifying a release

Each release publishes the module as an OCI package, `ghcr.io/norvexlabs/terraform-stowage-vm`,
signed keyless by this repository's release workflow from the release's tag. Check it with cosign
v3 before pinning its digest:

```sh
cosign verify ghcr.io/norvexlabs/terraform-stowage-vm@sha256:<digest> \
  --certificate-identity https://github.com/norvexlabs/terraform-stowage-vm/.github/workflows/release.yml@refs/tags/v<x.y.z> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

The release also carries `package.ref` (the reference by digest) and `package.ref.sigstore.json`,
its signature on ECDSA P-384 (see "Releasing" in [README.md](README.md)).

From 0.9.1 on, the package also has a build provenance attestation, which names the commit and the
workflow run that published it. Check it with the GitHub CLI (2.68 or later):

```sh
gh attestation verify oci://ghcr.io/norvexlabs/terraform-stowage-vm@sha256:<digest> --repo norvexlabs/terraform-stowage-vm \
  --signer-workflow norvexlabs/terraform-stowage-vm/.github/workflows/release.yml --source-ref refs/tags/v<x.y.z>
```

## Scope

This policy covers what this repository ships: the OpenTofu module package (the root module and
`modules/`). A vulnerability in a third-party component (a base image, a dependency, the providers
it calls) goes to that component's maintainers; tell us too if a release of ours ships it.
