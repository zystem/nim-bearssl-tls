# Contributing

- **Bugs and ideas**: open an issue. **Security problems**: not in an issue; see
  [SECURITY.md](SECURITY.md).
- **Build and test**: `nimble install -d -y`, then `nimble test`, `nimble asan`, `nimble lint`,
  `nimble coverage` ([docs/building.md](docs/building.md)).
- **Coding standard**: [NEP-1](https://nim-lang.org/docs/nep1.html), the Nim style guide, for the
  Nim code; C99 with POSIX, `-W -Wall` clean, for gtls.c. It is enforced: `nimble lint` fails on any
  warning or style finding (`--styleCheck:error`), and gtls.c is built with `-Werror` by
  `tools/build_gtls.py` and analysed by CodeQL. A pull request that fails them is not merged.
- **Comments** say why, not what. A secret in C memory is wiped with `secure_zero` before it is
  freed.
- **Tests**: a change of behaviour comes with a test that fails without it. Tests write JUnit XML
  (`tests/junit.nim`) and are read by a parser, never by matching console text. No test or check is
  switched off, skipped or weakened to make a change pass.
- **Versions**: every change that reaches `main` raises the version in `bearssl_tls.nimble` and has
  a section in `CHANGELOG.md` (`tests/tversion.nim` checks it; [CHANGELOG.md](CHANGELOG.md) says why).
- **Documents**: a new message has a line in [docs/troubleshooting.md](docs/troubleshooting.md), a
  new exported name one in [docs/api.md](docs/api.md), a new page one in
  [docs/README.md](docs/README.md); `tests/tdocs.nim` checks all three. A command in a document
  comes with what it prints; a claim that was not run says so.
- **Cryptography**: no primitive of our own; BearSSL's, and only published algorithms.
- **Commits**: a subject that says what changed and why; the body says what was run.
- **Sign-off (DCO)**: every commit carries `Signed-off-by: Name <email>` (`git commit -s`), which
  says you have the right to submit the work under the project's license ([DCO.md](DCO.md)). The
  DCO workflow checks every commit of a pull request.
- **License**: by contributing you agree that your work is under the MIT license of the project.
- **Conduct**: [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md). **Governance and roles**:
  [GOVERNANCE.md](GOVERNANCE.md). **Roadmap**: [docs/roadmap.md](docs/roadmap.md).

## When and how the tests run

- **By you, before a pull request**: `nimble test`, `nimble lint`; `nimble asan` and
  `nimble coverage` when you change C or the paths through it.
- **Automatically**, on every pull request and every push to `main`: the tests with Nim 2.2.12 and
  2.4.0 (plain and `-std=c99`), the tests under ASan, UBSan and LSan, `nimble lint`, the coverage
  (at least 80%), CodeQL on gtls.c, the DCO check and Dependency Review. Scorecard runs weekly. A
  release runs the CI again before it publishes anything. The tests are never run again to make
  them pass.
