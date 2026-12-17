# Making a release

How-to, for a maintainer ([GOVERNANCE.md](../GOVERNANCE.md)). A release is a signed tag `vX.Y.Z`
on `main`; [`.github/workflows/release.yml`](../.github/workflows/release.yml) does the rest: the CI
again, the source archive, the SBOM, the VEX document, the keyless signatures, the build provenance
and the GitHub release. No person holds a key of the project except their own SSH key for the tag.

## The version is already on `main`

Every change that reaches `main` carries a new version in `bearssl_tls.nimble` and a section in
`CHANGELOG.md` ([CHANGELOG.md](../CHANGELOG.md), `tests/tversion.nim`). A release tags one of those
versions; it does not need a pull request of its own unless a document must change first.

[Semantic Versioning](https://semver.org/): a fix or a change of documents is the third number; a
new feature the second; a break of compatibility the first (the second while it is 0.x).

## Before

1. `main` is green and `git pull --ff-only` is done.
2. [supported-versions.md](supported-versions.md) names the release as the latest, and
   [vex/bearssl_tls.openvex.json](../vex/bearssl_tls.openvex.json) is current: raise its `version`
   and `timestamp` if a statement changed ([security-policies.md](security-policies.md)). If either
   needs a change, it goes in through a pull request (and so with a new version) first. So the
   release is made from that pull request's version: the one that bumps `bearssl_tls.nimble`, names
   the release in `supported-versions.md` and in the README, and has its changelog section. The tag
   goes on the commit that pull request makes on `main`. (v0.3.10 and v0.3.14 were tagged first and
   the documents followed; the next release does not repeat that.)
3. `python3 tools/release_files.py check vX.Y.Z` says the tag, `bearssl_tls.nimble` and
   `CHANGELOG.md` agree.

## The tag

4. A signed annotated tag on `main`, with your SSH key (set up once, below):

   ```bash
   git tag -s -m "vX.Y.Z" vX.Y.Z
   git -c gpg.ssh.allowedSignersFile=allowed_signers tag -v vX.Y.Z
   git push origin vX.Y.Z
   ```

   (`allowed_signers` as in [verifying-releases.md](verifying-releases.md).) The tag starts the
   workflow `Release`. It runs `ci.yml` first and publishes only if that passes.
5. Watch it: `gh run watch`.

## After

6. Check the release as a user would ([verifying-releases.md](verifying-releases.md)): `sha256sum
   -c`, `cosign verify-blob` of the three files, `gh attestation verify` of the archive. Record the
   run there, with the date.
7. If something is wrong with a release, do not move or delete the tag: fix it on `main` and make
   the next release; say what was wrong in its section of the changelog.

## Setting up the signature of a tag (once)

```bash
git config --local gpg.format ssh
git config --local user.signingkey ~/.ssh/KEY.pub     # the private key in ssh-agent
```

Add the public key to your GitHub account as a signing key (Settings → SSH and GPG keys → New SSH
key → Signing Key), and add it with your login to the table in
[verifying-releases.md](verifying-releases.md) in a pull request.
