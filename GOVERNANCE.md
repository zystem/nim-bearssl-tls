# Governance

bearssl_tls is a small project run by two maintainers. This file says how it is run, so that a
contributor knows what to expect, a user knows what the controls are, and the project can go on if
one of the two cannot.

## Members and roles

| Member | Role | Access to sensitive resources |
|---|---|---|
| `zystem` (the owner of the repository) | maintainer: decides, reviews and merges, makes releases, answers security reports, holds the settings of the repository (branch protection, security settings, Renovate) and the badge entry | admin of the repository and its settings; write access to the CI (the CI has no long-lived secrets: [docs/security-policies.md](docs/security-policies.md)) |
| `Juliesergienko` (collaborator, invited 2026-12-08) | second maintainer: reviews and merges pull requests, triages and closes issues, makes releases (a signed tag; the workflow `Tag` checks it) | write access to the repository (the most a collaborator of a personal repository can have); editor of the badge entry |
| contributors | anyone who sends a pull request or an issue | none |

This is the complete list of members with access to sensitive resources; it is changed in this
file when a permission is granted or removed.

## How the project is run

- **Decisions** are made by the maintainers, in the open: in issues and pull requests, with the
  reasons in the commit message or in `docs/`. When the two disagree, the owner decides.
- **Contributions** come as pull requests and follow [CONTRIBUTING.md](CONTRIBUTING.md).
- **Escalated permissions** (write access, the right to make releases, access to the settings) are
  given only to a person who has contributed accepted changes over time, whose identity is known to
  the owner, who uses two-factor authentication (GitHub requires it of anyone who contributes
  code), and whom the owner has reviewed before the permission is granted. The owner reviews the
  list of collaborators at each release and removes those who are no longer active.
- **Releases** are a tag signed with the SSH key of the maintainer who makes it, and nothing else
  ([docs/releasing.md](docs/releasing.md)); the workflow `tag.yml` checks the tag and publishes
  nothing. No person holds a signing key of the project; the keys of the maintainers are in
  [docs/allowed_signers](docs/allowed_signers) and listed in
  [docs/verifying-releases.md](docs/verifying-releases.md).
- **Review of changes**: every change to `main` is a pull request that the automatic gates check
  ([docs/security-policies.md](docs/security-policies.md)); branch protection requires them, also
  of the owner. The maintainers review each other's changes by convention. An approval by a person
  other than the author is **not** enforced: one maintainer is the active author, and a rule that
  demands another person's approval would stop every merge when the other is away.
- **Security reports** go as in [SECURITY.md](SECURITY.md).

## If one maintainer cannot go on

The project must be able to create and close issues, accept changes and make a release within a
week of the loss of either maintainer.

| Task | What it needs | Who can do it |
|---|---|---|
| create and close issues, label and answer | write access | either |
| review and merge a pull request | write access; the checks pass (branch protection on `main`) | either |
| make a release | write access to push a tag; the steps of [docs/releasing.md](docs/releasing.md); the workflow `tag.yml` only checks the tag | either; the tag is signed with the key of whoever makes it |
| update the dependencies | Renovate opens pull requests for the actions and the pins of the nimble files; the nim-bearssl pin waits for the maintainer's approval on the dashboard | either |
| change the settings, branch protection, security settings; give or take access | admin | the owner only (a personal repository has no role between write and owner) |
| read private vulnerability reports | admin or security manager | the owner only; [SECURITY.md](SECURITY.md) says what happens when the owner is away |

Nothing else is needed: the CI keeps no secret a person could lose, the project has no domain
name, and the license (MIT) lets anyone who has the repository carry on. If the **owner** cannot
go on, the second maintainer carries on with write access as above; taking over the settings and
the badge entry needs the owner's account to be handed over (GitHub's account successor) or the
repository to be transferred.
