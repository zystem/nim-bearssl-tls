# Verifying a release

How-to: check a release before you use it. A release that fails any check must not be used; report
it as in [SECURITY.md](../SECURITY.md).

Since v0.3.20 a release is **only a tag** `vX.Y.Z`, signed with the SSH key of the maintainer who
made it: this is a library that is used from source, and there is no file to sign. Check the tag
([The tag](#the-tag) below). The workflow [`tag.yml`](../.github/workflows/tag.yml) runs the whole
CI on the tag and checks the signature; it publishes nothing.

The releases up to and including v0.3.19 (v0.1.3, v0.3.4, v0.3.10, v0.3.14, v0.3.19) were made with
files by an earlier workflow, `release.yml`, now removed; they stay as they are. The next three
sections are how to check those files.

## The files of release vX.Y.Z (up to v0.3.19)

| File | What it is | Checked with |
|---|---|---|
| `bearssl_tls-X.Y.Z.tar.gz` | the sources at the tag (`git archive`) | `.sha256`, `cosign verify-blob`, `gh attestation verify` |
| `bearssl_tls-X.Y.Z.tar.gz.sha256` | its SHA-256 | — |
| `bearssl_tls.spdx.json` | the software bill of materials (SPDX 2.3): this package, the nim-bearssl fork and the BearSSL fork, each at the commit it is built from | `cosign verify-blob` |
| `bearssl_tls.openvex.json` | the VEX document: known vulnerabilities of what is shipped that do or do not affect it ([security-policies.md](security-policies.md)) | `cosign verify-blob` |
| `*.sigstore.json` | a keyless signature bundle for each of the three files above | — |

A program that uses nimble does not need the archive: pinning the tag or its commit gives the same
sources. Verify the tag then (below), or compare the archive's content with your checkout.

## Integrity

```bash
sha256sum -c bearssl_tls-X.Y.Z.tar.gz.sha256
```

## Who built it

The signature is keyless (sigstore): the certificate names the workflow that signed, and a public
log records it. The expected identity is the release workflow of `zystem/nim-bearssl-tls` on a tag
`v*`; the issuer is GitHub Actions.

```bash
cosign verify-blob \
  --bundle bearssl_tls-X.Y.Z.tar.gz.sigstore.json \
  --certificate-identity-regexp '^https://github.com/zystem/nim-bearssl-tls/\.github/workflows/release\.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  bearssl_tls-X.Y.Z.tar.gz
```

The same for `bearssl_tls.spdx.json` and `bearssl_tls.openvex.json` with their bundles. The build
provenance attestation (SLSA) of the archive says from which commit and workflow run it was made:

```bash
gh attestation verify bearssl_tls-X.Y.Z.tar.gz -R zystem/nim-bearssl-tls
```

The SBOM and the VEX document have the signature only; `gh attestation verify` answers "Not Found"
for them, and that is expected.

## The tag

The tag `vX.Y.Z` is an annotated tag signed with the SSH key of the maintainer who made the
release. The keys:

| Maintainer | Key | Fingerprint |
|---|---|---|
| `zystem` | `ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHPp5WWSw0xFjlzPEtln90NY8dc7MUvkun/14yTINPM/` | `SHA256:lW4afK66UsIcTD4xXiwz2vutEsLvEYqYk+pTx+MuPHo` |
| `Juliesergienko` (added 2026-12-28) | `ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB7KC9/qbsWxk9Uhvxkzbp0bP8tr60UZM7a+DdjtddsN` | `SHA256:CJ6sDaGpNVxXxgfEprcfe2dzmDGtEaJmmhc2vsnVSgU` |

The key is also published on https://github.com/zystem.keys. A maintainer adds their own key here
when they first make a release ([releasing.md](releasing.md)). To check a tag:

```bash
git clone https://github.com/zystem/nim-bearssl-tls && cd nim-bearssl-tls
git -c gpg.ssh.allowedSignersFile=docs/allowed_signers tag -v vX.Y.Z
```

(`docs/allowed_signers` is the key of the table above in the form git reads; it is only as
trustworthy as the repository, so compare the fingerprint with the one on the maintainer's GitHub
profile and with https://github.com/zystem.keys. `python3 -I tools/check_tag.py vX.Y.Z` runs the
same check and also compares the tag with the version and the changelog.)

It prints `Good "git" signature for 10708003+zystem@users.noreply.github.com with ED25519 key SHA256:lW4afK66UsIcTD4xXiwz2vutEsLvEYqYk+pTx+MuPHo`.
A tag of the second maintainer prints `Good "git" signature for * with ED25519 key SHA256:CJ6sDaGpNVxXxgfEprcfe2dzmDGtEaJmmhc2vsnVSgU`: her line in
`docs/allowed_signers` has the principal `*` (any name) and `namespaces="git"` (the key counts for Git signatures only), so the key is what is checked, not a name. A key that is not in the
file prints `No principal matched.` and `git tag -v` exits 1. No tag has been signed with her key yet (2026-12-28): her first
release is to be checked with this command before it is relied on.
Without `gpg.ssh.allowedSignersFile`, `git tag -v` prints nothing about the signature: that does
not mean the tag is unsigned.

## Runs

| Release | Date | What was run | Result |
|---|---|---|---|
| 0.1.3 | 2026-12-10 | the release workflow on tag `v0.1.3` (commit 411348f; CI on the tag, archive, SBOM, VEX, signatures, provenance, GitHub release); then on Linux x86-64: `sha256sum -c`, `cosign verify-blob` of the archive, the SBOM and the VEX, `gh attestation verify` of the archive, `git tag -v` with the key above | all passed. `gh attestation verify` printed nothing and exited with 0; its output was not read |
| 0.3.4 | 2026-12-14 | the release workflow on tag `v0.3.4` (commit 202d7c9; CI on the tag with all 8 jobs, archive, SBOM, VEX, signatures, provenance, GitHub release); then on Linux x86-64, from the files of the GitHub release: `sha256sum -c`, `cosign verify-blob` of the archive, the SBOM and the VEX, `gh attestation verify` of the archive, `git tag -v` with the key above; and a rebuild of the archive with `git archive --format=tar.gz --prefix=bearssl_tls-0.3.4/ v0.3.4`, compared by SHA-256 | all passed. `gh attestation verify` printed nothing and exited with 0; its output was not read. The archive built here with `git archive --format=tar.gz` has the same SHA-256 as the release's (`5932eb714e01d3d5…`) |
| 0.3.10 | 2026-12-17 | the release workflow on tag `v0.3.10` (commit 8b61544; CI on the tag with all jobs, archive, SBOM, VEX, signatures, provenance, GitHub release), run 2026-12-16; then on Linux x86-64, from the files of the GitHub release: the SHA-256 of the archive against its `.sha256` (Python `hashlib`), `cosign verify-blob` of the archive, the SBOM and the VEX, `gh attestation verify` of the archive (one attestation, the identity is `release.yml` on `refs/tags/v0.3.10`), `git tag -v` with `allowed_signers` (Good signature, key SHA256:lW4afK66…), `nimble install bearssl_tls` in an empty nimble directory (it installed 0.3.10) | all passed; the checks are by the maintainer who made the release |
| 0.3.14 | 2026-12-17 | the release workflow on tag `v0.3.14` (commit 88d47f2; CI on the tag with all 10 jobs, archive, SBOM, VEX, signatures, provenance, GitHub release); then on Linux x86-64, from the files of the GitHub release: the SHA-256 of the archive against its `.sha256` (Python `hashlib`), `cosign verify-blob` of the archive, the SBOM and the VEX, `gh attestation verify` of the archive (one attestation, the identity is `release.yml` on `refs/tags/v0.3.14`), `git tag -v` with `allowed_signers` (Good signature, key SHA256:lW4afK66…), `nimble install bearssl_tls` with an empty nimble directory and an empty `HOME` (it installed 0.3.14; with only `NIMBLE_DIR` set it installed 0.3.10 from an older clone in `~/.nimble/pkgcache`, so that check needs the empty `HOME`) | all passed; the checks are by the maintainer who made the release; the documents named the release after the tag, not before (the changelog of 0.3.15 says so) |
| 0.3.19 | 2026-12-19 | the release workflow on tag `v0.3.19` (commit 916560d; CI on the tag, 12 jobs of the run all passed, archive, SBOM, VEX, signatures, provenance, GitHub release); then on Linux x86-64, from the files of the GitHub release: the SHA-256 of the archive against its `.sha256` (Python `hashlib`), `cosign verify-blob` of the archive, the SBOM and the VEX (Verified OK each), `gh attestation verify` of the archive (exit 0, one attestation, the identity is `release.yml` on `refs/tags/v0.3.19`, commit 916560d), `git tag -v` with `allowed_signers` (Good signature, key SHA256:lW4afK66…), `nimble install bearssl_tls` with an empty nimble directory, an empty `HOME` (only `.choosenim` linked, for the Nim of the machine) and an empty working folder (it installed 0.3.19; run from the folder of a checkout, nimble installs that checkout's dependencies and not the package) | all passed; the checks are by the maintainer who made the release; the documents named the release before the tag |
| 0.3.23 | 2026-12-20 | the workflow `Tag` on tag `v0.3.23` (commit f42f620, the merge of the pull request that names the release; CI on the tag and `tools/check_tag.py`: tag = nimble version = newest changelog section, annotated, signature good), run 2026-12-20; then on Linux x86-64: `git tag -v` with `allowed_signers` (Good signature, key SHA256:lW4afK66…; `git cat-file -t` says `tag`), `nimble install bearssl_tls` with an empty nimble directory, an empty `HOME` (only `.choosenim` linked, for the Nim of the machine) and an empty working folder (it installed 0.3.23; `nimblemeta.json` says `vcsRevision` f42f620), and a program with `import bearssl_tls` built and run against it (printed `ok`) | all passed; the checks are by the maintainer who made the release; a tag only, no files to check; the documents named the release before the tag |

Not run: a check by someone other than the maintainer who made the release; a rebuild of the archive
by another maintainer or on another machine (the one above was made by the same person on the same
machine).
