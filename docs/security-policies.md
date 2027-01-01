# Security policies of the project

Reference: the rules the project holds itself to. The automatic parts are in
[`.github/workflows/`](../.github/workflows/); what each pull request must pass is the check
`CI result` and the others listed under "Automatic gates".

## Automatic gates

Every pull request to `main` runs, and branch protection on `main` requires them to pass:

| Check | Workflow | Fails on |
|---|---|---|
| `CI result` | `ci.yml` | any failure of: the tests with Nim 2.2.12 and 2.4.0 (plain and `-std=c99`), the tests under ASan, UBSan and LSan, `nimble lint` (any warning or style finding), statement coverage under 80% |
| `dco / Signed-off-by` | `dco.yml` (the shared workflow of zystem/ci) | a commit without `Signed-off-by:` |
| `dependency-review / dependency-review` | `dependency-review.yml` (shared, zystem/ci) | a dependency with a known High or Critical vulnerability, or a license outside the list below |
| `Analyze (c-cpp)` | `codeql.yml` | CodeQL's findings in gtls.c are reported in the repository's code-scanning page |

Scorecard (`scorecard.yml`) runs weekly and on every push to `main`.

## Findings in dependencies and licenses

The dependencies are the nim-bearssl fork (pinned by commit in `bearssl_tls.nimble`), which carries
the BearSSL fork (pinned by its `bearssl/csources.versions`), and the GitHub Actions of the
workflows (pinned by commit, moved by Renovate, `renovate.json`; its custom managers read the commit pins of the nimble files, and
the nim-bearssl pin is proposed only after the maintainer approves it on the dashboard). The
maintainers follow the BearSSL fork's releases and security advisories, and its session of work
announces each release ([building.md](building.md), "Dependencies").

| Severity (CVSS) | A fix exists | No fix exists |
|---|---|---|
| Critical, High | fixed (the pin moved) before the next release, and a release made at once if the code is reachable | recorded in the VEX document with the reason it is not reachable, or a mitigation applied |
| Medium | within 30 days | recorded |
| Low | at the next routine update | none |

Licenses: dependencies must be under permissive licenses (MIT, Apache-2.0, BSD-2-Clause,
BSD-3-Clause, ISC, MPL-2.0, 0BSD, Unlicense, CC0-1.0); Dependency Review refuses the rest.

**Before a release**: the CI of the tagged commit is green (the workflow `Tag` runs it again),
and no Critical or High finding with a fix is open.

## Vulnerabilities that do not affect the project (VEX)

A finding in a component the release ships (the BearSSL fork, the nim-bearssl fork) is fixed or
accounted for in [`vex/bearssl_tls.openvex.json`](../vex/bearssl_tls.openvex.json) (OpenVEX):
`not_affected` with a justification, `affected` with the action to take, `fixed`, or
`under_investigation`. The document is reviewed with every release and whenever a new finding is
reported; it lives in the repository, and a later release is a tag with no file to attach it to (releases up to v0.3.19 have a signed copy). Today it has no statement: no finding is
known.

## Findings of static analysis

Tools: CodeQL on gtls.c (every push and pull request, and weekly); `nim check` with all warnings
and the style check for the Nim code (`nimble lint`, fails on any finding); gtls.c builds with
`-W -Wall -Werror` (`tools/build_gtls.py`).

A finding of any severity is fixed before the change is merged, or explained next to the code. A
CodeQL finding that appears after a merge is fixed within 14 days for High and Critical, 30 days for
the rest.

## Secrets and credentials

- No secret is in the repository. The private keys under `tests/certs/` are test keys made for the
  tests, trusted by nothing outside them ([tests/certs/README.md](../tests/certs/README.md)).
- The CI holds no long-lived secret: a release is a tag signed by a maintainer with their own SSH key,
  and no workflow signs or publishes anything. A new secret in the CI needs a reason in the
  pull request and is limited to the job that needs it.
- The package itself reads no secret from files or the environment: the program gives it the key
  ([production.md](production.md)).

## Support of releases

See "What is supported" in [SECURITY.md](../SECURITY.md) and [supported-versions.md](supported-versions.md).
