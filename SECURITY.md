# Security policy

bearssl_tls carries the TLS of the programs that use it, so a report of a weakness is welcome and
is read first.

## Reporting

- Anything that could weaken TLS (a peer accepted that should be refused, a secret left in memory,
  a crash or a hang on what a peer sends) is reported privately: GitHub's private vulnerability
  reporting of this repository
  ([Security → Report a vulnerability](https://github.com/zystem/nim-bearssl-tls/security/advisories/new)).
- Do not put details of an unfixed problem into a public issue.
- Say what you saw, on which commit or release, and how to see it again; a failing test is the best
  report.
- A problem in BearSSL itself belongs to the fork [zystem/BearSSL](https://github.com/zystem/BearSSL)
  (and, if it is in the original code too, to BearSSL's author); report it there the same way. If
  you are not sure where it is, report it here.

## Coordinated disclosure, and the timeframe

- **Acknowledgement** within 7 days of a report; an assessment (confirmed, not reproducible, not a
  vulnerability) within 14 days.
- **Fix**: a confirmed problem is fixed and tested first; for High and Critical severity the target
  is a release within 30 days, for the rest the next release. The reporter is told when the fix is
  ready.
- **Disclosure**: after the fix is released, or 90 days after the report if no fix is possible,
  whichever is first (earlier by agreement). The problem is then described in the changelog and in
  a GitHub security advisory, with the people who reported it named if they wish.
- **Contact**: the private vulnerability reporting of this repository. GitHub shows those reports
  to the owner only; if the owner does not answer within 7 days, open a **public issue that holds no
  details** ("security contact request") and mention `@Juliesergienko`, the second maintainer, who
  then arranges a private channel with you and handles the report as described here.

## What is supported

- **Scope**: the latest release, which gets every security fix, and the head of `main`. An earlier
  release does not get a fix: update to the latest.
- **Duration**: a release is supported until the next one is made; the previous minor release
  (0.1.x when 0.2.0 is out) gets fixes for High and Critical problems for 30 days after the new one.
  The project is young (first release in December 2026) and has no long-term-support line.
- **End of support**: when a release stops being supported it is said in the changelog section of
  the release that replaces it, and in [docs/supported-versions.md](docs/supported-versions.md).

How a release is verified: [docs/verifying-releases.md](docs/verifying-releases.md). The policies
for dependencies, analysis and secrets: [docs/security-policies.md](docs/security-policies.md). What
is protected, from whom: [docs/threat-model.md](docs/threat-model.md).

## Vulnerabilities in components that do not affect the project

They are published as a VEX document (OpenVEX):
[vex/bearssl_tls.openvex.json](vex/bearssl_tls.openvex.json), in the repository (releases up to v0.3.19 also have a signed copy as a file; later ones are only a tag).
