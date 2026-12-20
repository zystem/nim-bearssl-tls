# Making a release

How-to, for a maintainer ([GOVERNANCE.md](../GOVERNANCE.md)). A release is a signed tag `vX.Y.Z`
on `main`, and that is all: this is a library that is used from source, so a release has no file (no
archive, no SBOM, no signature bundle). The workflow [`tag.yml`](../.github/workflows/tag.yml) runs
the whole CI on the tag and checks that the tag, `bearssl_tls.nimble` and `CHANGELOG.md` agree and
that the signature of the tag is good for a key of [`docs/allowed_signers`](allowed_signers); then the shared
workflow `release-library.yml` of zystem/ci checks the tag again and makes the GitHub release with the
notes of the changelog and no files (not run on a real tag yet). No
person holds a key of the project except their own SSH key for the tag. (v0.1.3, v0.3.4, v0.3.10,
v0.3.14 and v0.3.19 were made with files by an earlier workflow; they stay as they are.)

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
3. `python3 -I tools/check_tag.py vX.Y.Z` (after the tag is made, step 4) says the tag,
   `bearssl_tls.nimble` and `CHANGELOG.md` agree and the signature is good.

## The tag

4. A signed annotated tag on `main`, with your SSH key (set up once, below):

   ```bash
   git tag -s -m "vX.Y.Z" vX.Y.Z
   git -c gpg.ssh.allowedSignersFile=allowed_signers tag -v vX.Y.Z
   git push origin vX.Y.Z
   ```

   (`allowed_signers` is [docs/allowed_signers](allowed_signers); the other forms are in
   [verifying-releases.md](verifying-releases.md).) The tag starts the workflow `Tag`: the CI again,
   and the check of step 3. It publishes nothing.
5. Watch it: `gh run watch`.

## After

6. Check the release as a user would ([verifying-releases.md](verifying-releases.md)): `git tag -v`
   with `docs/allowed_signers`, and `nimble install bearssl_tls` with an empty nimble directory, an
   empty `HOME` and an empty working folder. Record the run there, with the date.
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
