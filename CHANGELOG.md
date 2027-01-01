# Changelog

Every change that reaches `main` comes with a new version in `bearssl_tls.nimble` and a section
here (there is no "Unreleased"). Programs pin this package by commit, and Nim picks among the
installed copies of one package by version alone, the first one it finds when two are equal: two
commits with one version would let a program build against either. `tests/tversion.nim` checks
that the version of the newest section is the one in `bearssl_tls.nimble`.

## 0.3.37 (2027-01-01)

No change of the API or of the code of the package: the Dependency Review check is the shared workflow of zystem/ci.

### Changed
- `.github/workflows/dependency-review.yml` calls `dependency-review.yml` of zystem/ci v0.1.7 (`c67981f…`) instead of
  running `actions/dependency-review-action` itself. The severity (`high`) and the license list are the same, passed as inputs.
  The shared one writes no summary comment (it has no `pull-requests: write`); ours did not either. Its required check
  is named `dependency-review / dependency-review`, not `Dependency Review`: the branch rules need the new name.
  Run before this change: the dependency graph of the repository answers (`dependency-graph/sbom`). Not run: the shared workflow
  on this repository (it ran only on the pull request of zystem/ci itself until this one).

## 0.3.36 (2026-12-29)

No change of the API or of the code of the package: Renovate no longer waits for Monday.

### Changed
- `renovate.json`: the `schedule` (`before 6am on monday`) is removed. It was set while the BearSSL release was not out;
  that release (v0.7.0) is made, so the updates need not wait. The self-hosted Renovate runs every hour, so a pull request
  for a new version opens within the hour. `timezone` and `prConcurrentLimit` (5) stay; the nim-bearssl pin still needs the
  approval on the dependency dashboard. The file is valid JSON; `renovate-config-validator`: not run.

## 0.3.35 (2026-12-28)

No change of the API or of the code of the package: the second maintainer's key may sign a release.

### Added
- `docs/allowed_signers`: the SSH signing key of Juliesergienko, the second maintainer (SHA256:CJ6sDaGpNVxXxgfEprcfe2dzmDGtEaJmmhc2vsnVSgU), with the principal `*` and `namespaces="git"` (the key is good for the signature of Git only, not for `ssh-keygen -Y sign` of a file);
  `docs/verifying-releases.md` lists it. `tools/check_tag.py` and the shared release workflow read this file, so a tag she signs passes
  the check. Run 2026-12-28 with a throwaway key: a listed key gives `Good "git" signature for *` (exit 0), an unlisted one
  `No principal matched.` (exit 1). A line with `namespaces="file"` gives `key is not permitted for use in signature namespace "git"` (exit 1). Not run: a tag signed with her own key.

## 0.3.34 (2026-12-27)

No change of the API or of the code of the package: the dudect run says what it ran on.

### Added
- `tools/runner_info.py`, a step of `dudect.yml`: prints the CPU, the compiler and the kernel to the log and
  to the step summary. Reason: the self-test `selftest-constant-time-compare` failed in both runs
  of 2026-12-26 and 2026-12-27 (|t| 122 and 157; 2.14 on 2026-12-20, 1.0 to 2.3 in four local runs),
  while the four signing scenarios passed; a CPU model that differs from run to run is the suspect,
  not yet shown. No threshold, time or scenario is changed.

## 0.3.33 (2026-12-26)

No change of the API or of the code of the package: nim-analyzer runs in CI.

### Added
- `.github/workflows/analyzer.yml` and `tools/run_nim_analyzer.py`: nim-analyzer 0.2.0 (image
  `ghcr.io/zystem/nim-analyzer`, pinned by digest) on `src/bearssl_tls.nim`, on every pull request
  and on `main`. SARIF goes to code scanning, the JUnit XML is checked by `tools/check_junit.py`
  and kept. First run (2026-12-26, local): 0 findings, 14 cases. The tests and examples are not
  analysed.

## 0.3.32 (2026-12-25)

No change of the API or of the code of the package: CI takes Nim 2.4.0 from the owner's mirror image.

### Changed
- `tools/install_nim.py` (new) copies Nim 2.4.0 out of `ghcr.io/zystem/nim-upstream`, pinned by
  digest, and puts it on the PATH. `ci.yml` (all jobs except Nim 2.2.12 of the test matrix, which
  is not in the mirror), `dudect.yml` and `codeql.yml` use it instead of `setup-nim-action`.
  Reason: on 2026-12-25 `nim-lang.org` answered HTTP 522 and the dudect run (51804282961) failed
  in 34 seconds, before it measured anything.

## 0.3.31 (2026-12-24)

No change of the API or of the code of the package: the dudect test signs with certificates of one length.

### Fixed
- `tests/dudect.nim`: the first long run (GitHub, 2026-12-20) reported a leak of EC P-256 signing
  (|t| 62 and 12). It was the length of the certificate, not the key: the five keys had certificates of 619
  to 851 bytes. Each key now signs with a self-signed certificate of `tests/certs/dudect/` (made by
  `tools/make_dudect_certs.py`), all of one length in a group, and the test stops if they differ. The
  threshold and the time are unchanged.

## 0.3.30 (2026-12-24)

No change of the API or of the code: `renovate.json` uses the shared Nim preset.

### Changed
- `renovate.json` extends `github>zystem/renovatebot:nim` (the Nim version of the workflows, the
  runner label kept, nimble pins by tag) and sets the timezone UTC and at most 5 open pull requests, as
  the other Nim repositories do. The two own managers stay, because the preset does not read a commit
  pin with a version comment (nim-chronos) and leaves the nim-bearssl fork out on purpose; the
  `actions` group and the dashboard approval of the fork pin stay too.

## 0.3.29 (2026-12-23)

No change of the API or of the code: the shared workflows move to zystem/ci v0.1.2.

### Changed
- `dco.yml`, `scorecard.yml` and `tag.yml` call `zystem/ci` v0.1.2 (`39804df`, a signed tag) instead of
  v0.1.1. The check names do not change. The artifact of the Scorecard run is now
  `scorecard-results` (SARIF and JSON). v0.1.2 also fixes the cache key of the fuzz workflows and runs
  `vm.mmap_rnd_bits=28` before an ASan build; this repository does not use them yet.

## 0.3.28 (2026-12-21)

No change of the API or of the code: the long fuzz run has one place.

### Changed
- `cflite_batch.yml` has no `schedule:` any more, only `workflow_dispatch`. The regular long run is
  on Buildbot through `tools/fuzz.py`; its first run passed on 2026-12-21 (3 targets of 1200 s each,
  measured 1201 s, no crash). `docs/fuzzing.md` says so.

## 0.3.27 (2026-12-21)

No change of the API, and none of the code of a normal build: Renovate replaces Dependabot.

### Changed
- `renovate.json` replaces `.github/dependabot.yml` (Dependabot cannot read nimble): the GitHub
  Actions (including the `zystem/ci` hash) in one group, the base images, and two custom managers for
  the commit pins of the nimble files (nim-chronos by its version comment; the nim-bearssl fork,
  only after the maintainer approves it on the dashboard). `tools/ci/chronos-deps/chronos_deps.nimble`
  gets the `# v4.6.0` comment the manager reads. The documents say Renovate.

## 0.3.26 (2026-12-21)

No change of the API, and none of the code of a normal build: three workflows call the shared ones of
zystem/ci v0.1.1 (commit cb5dca8, called by hash).

### Changed
- `scorecard.yml` and `dco.yml` call `zystem/ci` (`scorecard.yml`, `dco.yml`); `tools/check_dco.py` is
  removed. The required check of the DCO is now named `dco / Signed-off-by`
  (`docs/security-policies.md`).
- `tag.yml` adds a job `release` that calls `release-library.yml`: the tag is checked again and a GitHub
  release with the notes of the changelog and no files is made. Our own `tools/check_tag.py` stays (it
  also compares the version and the changelog). The tag pattern is `v[0-9]+.[0-9]+.[0-9]+`.
- The short fuzz run of a pull request (`ci.yml`, job `fuzz`) stays its own: the shared
  `fuzz-pr-libfuzzer.yml` has no Nim on the runner and no `vm.mmap_rnd_bits=28`.

## 0.3.25 (2026-12-20)

No change of the API, and none of the code of a normal build: the check of the release v0.3.23 is recorded.

### Changed
- `docs/verifying-releases.md` and `README.md` record the check of the tag `v0.3.23` as run on
  2026-12-20 (the workflow `Tag`, `git tag -v`, `nimble install` with empty folders, a program built
  against the install). It was made by the maintainer who made the release.

## 0.3.24 (2026-12-20)

No change of the API, and none of the code of a normal build: `tools/fuzz.py` takes `--cache DIR`.

### Added
- `tools/fuzz.py --cache DIR` (the fifth flag of the fuzz contract, asked for by the shared Buildbot
  fuzz project): the packages nimble fetches, the Nim cache and the built targets go into `DIR`, not
  into `--corpus` and not into `HOME`. The flag is optional; without it nothing changes.
  Documented in `docs/fuzzing.md`.

## 0.3.23 (2026-12-20)

No change of the API, and none of the code of a normal build: the documents name the release v0.3.23.

### Changed
- `docs/supported-versions.md`, `README.md` and `docs/verifying-releases.md` name v0.3.23 as the
  latest release, made from this version as `docs/releasing.md` asks, and the first one that is only
  a signed tag (no files). 0.3.20 to 0.3.22 are listed as not released as files; their changes
  (the check of v0.3.19, `tools/fuzz.py` as the one entry point, a release as a signed tag) are in
  0.3.23. The check of the release by a user is not run yet: its row in `verifying-releases.md`
  says so and is filled after the tag.

## 0.3.22 (2026-12-20)

No change of the API, and none of the code of a normal build: a release is only a signed tag.

### Changed
- From the next release on, a release is a tag `vX.Y.Z` signed with the maintainer's SSH key and
  nothing else: no source archive, no `.sha256`, no SBOM, no VEX copy, no signature bundle and no
  provenance (this is a library used from source). `.github/workflows/release.yml` and
  `tools/release_files.py` are removed; `.github/workflows/tag.yml` runs the CI on the tag and
  `tools/check_tag.py` checks the tag, `bearssl_tls.nimble`, `CHANGELOG.md` and the signature
  against the new `docs/allowed_signers`. v0.3.19 and the releases before it keep their files.
  `docs/releasing.md`, `docs/verifying-releases.md`, `docs/supported-versions.md`, `README.md`,
  `SECURITY.md`, `GOVERNANCE.md`, `docs/security-policies.md` and `docs/building.md` say so.
  Scorecard's `Signed-Releases` and `Packaging` become "not applicable" (-1): accepted.
- Not run: `tag.yml` on a real tag (its first run is the next release); `tools/check_tag.py` was
  run on v0.3.19 on 2026-12-20 (the signature is good; the version check fails there, as it should,
  since `main` is further on).

## 0.3.21 (2026-12-20)

No change of the API, and none of the code of a normal build: one entry point for fuzzing.

### Changed
- `tools/fuzz.py --seconds N --corpus DIR --crashes DIR --junit FILE` builds the three targets, divides
  the seconds among them, keeps the corpus in `DIR/<target>/` (seeded from `fuzz/corpus/` when empty,
  merged at the end) and writes one JUnit file with the properties `seconds_requested`,
  `seconds_measured`, `execs` and `corpus_files`; it exits 0 only if nothing failed and each target
  measured 90 % of its seconds, and it stops when `vm.mmap_rnd_bits` is above 28. `tools/fuzz.py
  verify FILE` reads that file with an XML parser. The job `fuzz` of `ci.yml` uses it (180 s in all).
  The older forms (`build`, `run`, `seeds`, `cfl`) stay ([docs/fuzzing.md](docs/fuzzing.md)).
- Run on 2026-12-20 (60 s): all three targets ok. The long run on Buildbot is not run yet; the
  weekly schedule of `cflite_batch.yml` stays until it has passed there.

## 0.3.20 (2026-12-19)

No change of the API, and none of the code of a normal build: the check of v0.3.19 is recorded.

### Changed
- `docs/verifying-releases.md` and the install row of `README.md` record how v0.3.19 was checked on
  2026-12-19: tag signature, SHA-256, `cosign verify-blob` of the three files, `gh attestation
  verify`, and `nimble install` with an empty nimble directory, an empty `HOME` and an empty working
  folder. The check by someone other than the maintainer is still not run.

## 0.3.19 (2026-12-19)

No change of the API, and none of the code of a normal build: the documents name the release v0.3.19.

### Changed
- `README.md`, `docs/supported-versions.md` and `docs/verifying-releases.md` name v0.3.19 as the
  latest release, made from this version as `docs/releasing.md` asks. 0.3.15 to 0.3.18 are listed as
  not released as files (their changes, dudect and tlsfuzzer among them, are in 0.3.19). The check of
  the release by a user is not run yet: its row in `verifying-releases.md` says so and is filled
  after the tag.

## 0.3.18 (2026-12-18)

No change of the API, and none of the code of a normal build: tlsfuzzer against a server.

### Added
- `tests/tlsfuzzer_server.nim` (a test server) and `tools/tlsfuzzer.py` with `tools/tlsfuzzer-gate.json`:
  33 scripts of tlsfuzzer (25 for TLS 1.3, 8 for TLS 1.2, pinned commits) run against a server made
  with this package; the probes that are left out have their reasons in the file. The job `tlsfuzzer`
  of `ci.yml` runs them on every pull request ([docs/tlsfuzzer.md](docs/tlsfuzzer.md)). Nothing in the
  package was changed by what the scripts found: they found nothing that needed a change (the
  failures that were looked at were the test server's, or the way the fork treats an error, which is
  in its documents).

## 0.3.17 (2026-12-17)

No change of the API, and none of the code of a normal build: dudect covers RSA.

### Added
- dudect: two scenarios with an RSA 2048 server key (TLS 1.3, RSA-PSS, and TLS 1.2, PKCS#1 v1.5),
  the key `rsaserver` against four other keys of the same size (`tests/certs/rsa2048/`, self-signed,
  made on 2026-12-17). A try of 30 s on the laptop: |t| 1.53 and 2.29. The run of `dudect.yml` has
  four scenarios now, so the default is 3600 s each (four hours).

## 0.3.16 (2026-12-17)

No change of the API, and none of the code of a normal build: the statistical timing check.

### Added
- dudect: `tests/dudect.nim` (Welch t-test on the time of the server's signing, a fixed key against
  four others, with percentile cuts, two self-tests, JUnit XML), `gtls.c` times the signing call
  under `-DGTLS_DUDECT` only, and the workflow `dudect.yml` runs it for hours on GitHub Actions
  (Sundays 04:17 UTC and by hand). `docs/dudect.md`.

Run on 2026-12-17 on a laptop, short (420 s for each of TLS 1.3 and TLS 1.2): |t| 4.42 and 3.72, the
first growing with the number of measurements; the self-tests behave. Not run: the long run, another
CPU, RSA, P-384, P-521.

## 0.3.15 (2026-12-17)

No change of the code. The README, `docs/supported-versions.md` and `docs/verifying-releases.md`
name the release v0.3.14 (made 2026-12-17) as the latest and record how it was checked. The
documents were updated after the tag, not before, as `docs/releasing.md` asks; the file now says
how the next release avoids it (the pull request that bumps the version also names the release).
The check `nimble install bearssl_tls` needs an empty `HOME` too: with only `NIMBLE_DIR` set it
installed 0.3.10, from an older clone in `~/.nimble/pkgcache`.

## 0.3.14 (2026-12-17)

No change of the library or the API: more vectors in a test.

### Added
- `tests/twycheproof.nim` runs the Wycheproof vectors of ECDH on P-256 (355), P-384 (790) and P-521
  (661) the same way as X25519: the point goes into the key_share of a TLS 1.3 ClientHello; a
  `valid` point must be taken, an `invalid` one (not on the curve, another curve, a wrong
  encoding) and a compressed one must get the alert 47. The three files are in
  `tests/wycheproof/` and pinned by SHA-256 in `LOCK`.

Run on 2026-12-17: no deviation in any of the four files; the test fails when it expects no
refusals. Not run: the job on GitHub, ML-KEM, a TLS 1.2 server.

## 0.3.13 (2026-12-17)

No change of the library or the API: a test.

### Added
- `tests/twycheproof.nim`: the 518 Wycheproof vectors of X25519 (pinned in `tests/wycheproof/LOCK`,
  the same commit as `nim-bearssl`) put into the key_share of a TLS 1.3 ClientHello that a server
  session reads: a share that gives a non-zero secret must be taken (ServerHello), one that gives
  all zeros must get the alert 47. `docs/wycheproof.md`. `nimble test` runs it.

Run on 2026-12-17: 487 taken, 31 refused, no deviation; the test fails when it expects no refusals.
Not run: the ECDH vectors, ML-KEM, arm64, the job on GitHub.

## 0.3.12 (2026-12-17)

No change of the API, and none of the code of a normal build: the constant-time check of the
private key.

### Added
- TIMECOP: `tests/timecop.nim` (handshakes under Valgrind with our private key marked undefined),
  `tools/timecop.py` (runs each, reads the XML of Valgrind, JUnit result), `tests/timecop-known.json`
  (nine reports of BearSSL that are by design, each with its reason). `gtls.c` has the marks under
  `-DGTLS_TIMECOP`; without the macro they are nothing. The CI job `timecop`, part of "CI result".
  `docs/timecop.md`.

Run on 2026-12-17 locally (Valgrind 3.22.0): eight cases pass, in `-d:release` and `-O1`; the tool
fails on a report that is not in the list and on an entry that no run saw. Not run: the job on
GitHub, arm64, clang, dudect.

## 0.3.11 (2026-12-17)

No change of the code. The README, `docs/supported-versions.md` and `docs/verifying-releases.md` name
the release v0.3.10 (the first release since v0.3.4, made 2026-12-16) and record how it was checked.
Not done before the tag, as `docs/releasing.md` step 2 asks: `supported-versions.md` was updated after
it, in this change.

## 0.3.10 (2026-12-16)

No change of the library or the API: a third fuzz target.

### Added
- `fuzz/client_records.nim`: a libFuzzer target for a client session fed with a server's bytes
  (`pushRecords`), in eight configurations, with a seed corpus of real server answers
  (`fuzz/client_records_seeds.nim`, written by `tools/fuzz.py seeds`). It also checks that the
  handshake never finishes with bytes that no server of ours made. `ci.yml` builds and runs it.

Run on 2026-12-16: the target for 121 s (no finding), a negative test, and the ClusterFuzzLite image
under AddressSanitizer and UBSan. Not run: the workflows on GitHub with this target, Linux arm64.

## 0.3.9 (2026-12-16)

No change of the library or the API: a second fuzz target.

### Added
- `fuzz/server_records.nim`: a libFuzzer target for a server session fed with a client's bytes
  (`pushRecords`), in eight configurations, with a seed corpus of real ClientHellos
  (`fuzz/server_records_seeds.nim`, written by `tools/fuzz.py seeds`). `ci.yml` builds and runs it
  next to `peer_cert`; ClusterFuzzLite builds every target of `tools/fuzz.py`.

### Changed
- `tools/fuzz.py` builds the targets with `-d:useMalloc`, so that LeakSanitizer sees the memory.
- The artifact of the job `fuzz` is named `fuzz-targets`.

Run on 2026-12-16: the target for 121 s (no finding), a negative test, and the ClusterFuzzLite image
under AddressSanitizer and UBSan (200 000 inputs each). Not run: the workflows on GitHub with this
target, Linux arm64.

## 0.3.8 (2026-12-16)

No change of the library or the API: a fuzz target and the way it runs.

### Added
- `fuzz/peer_cert.nim`: a libFuzzer target (clang, through C) for `parsePeerCert`, with a seed
  corpus in `fuzz/corpus/peer_cert/` and the checks of what the page promises.
- `tools/fuzz.py` (build, run, seeds, and the build step of ClusterFuzzLite). Nim 2.4.0 in the
  ClusterFuzzLite image is copied from `ghcr.io/zystem/nim-upstream`, pinned by digest.
- `ci.yml`: the job `fuzz` (60 s per target, the JUnit XML checked), part of "CI result".
- ClusterFuzzLite: `.clusterfuzzlite/`, `cflite_pr.yml` (300 s on a pull request) and
  `cflite_batch.yml` (weekly, one hour per sanitizer).
- `docs/fuzzing.md`; `docs/roadmap.md` names the handshake targets as what is next.

Run on 2026-12-16: the target for 91 s (no finding), and built and run under the ClusterFuzzLite
image with AddressSanitizer and with UBSan. Not run: the new workflows on GitHub, Linux arm64.

## 0.3.7 (2026-12-15)

Documents only. No change of the code or the API.

### Changed
- `README.md`, "Install": `nimble install bearssl_tls` now works, because the package is in the
  nimble package list ([nim-lang/packages#3657](https://github.com/nim-lang/packages/pull/3657),
  merged 2026-12-15). Run on 2026-12-15 in an empty nimble directory: it installed 0.3.4 with the
  nim-bearssl fork and unittest2. Not run: a program that depends on it by name in its own
  `.nimble` file.

## 0.3.6 (2026-12-15)

Documents only. No change of the code or the API.

### Changed
- `README.md`, "Status": the statement coverage of the library is 93.0% (the CI run on `main` of
  2026-12-14, commit ee78ed8), not the 90.7% of 2026-12-09. The 90.7% in the entry of 0.1.x below
  stays: it is what that version had.

## 0.3.5 (2026-12-14)

Documents only. No change of the code or the API.

### Changed
- `docs/verifying-releases.md`: the checks of the release 0.3.4 (run on 2026-12-14), and what was
  not run.

## 0.3.4 (2026-12-14)

Documents only. No change of the code or the API. This is the version that is released (a tag
`v0.3.4`); it follows 0.1.3, the only release before it.

### Changed
- `docs/upgrading.md`: "To 0.3.4 from 0.1.3": the new API, and the two changes that a program may
  have to meet (a key of another certificate is refused when the identity is set, 0.3.1; an empty
  input of `parsePeerCert` is not `authenticated`, 0.3.0).
- `docs/supported-versions.md`: 0.3.4 is the latest release; 0.1.3 is the previous minor release.
- `README.md`: the install line names `v0.3.4`.

## 0.3.3 (2026-12-14)

An example with chronos, run by a test. No change of the library or the API.

### Added
- `examples/chronostls.nim` and `docs/guides/chronos.md`: a server and a client on chronos
  `StreamTransport`s in one event loop, the loop of the blocking example with `await`. It was on the
  roadmap. `tests/texample.nim` builds it, runs it and compares its output with the how-to.
- `bearssl_tls.nimble`: `taskRequires` of chronos (pinned by commit, v4.6.0) for the tasks `test`,
  `asan`, `lint` and `coverage`. A program that uses the package does not get chronos. The CI
  calls these tasks with `-y`, so that nimble fetches it without asking; the nimble of Nim 2.2.12
  ignores `taskRequires` (the first CI run of this change failed on it), so the `tests` job installs
  chronos from `tools/ci/chronos-deps/chronos_deps.nimble` (plain `requires`, the same pins,
  together with the fork of nim-bearssl so that nimble does not fetch the upstream package of that
  name).

### Changed
- `docs/roadmap.md`: the chronos example is out of "Next". `docs/guides/blocking-socket.md` points
  to the new page.
- `docs/building.md`: 12 programs, 118 cases.

## 0.3.2 (2026-12-14)

Documents only. No change of the code or the API.

### Changed
- `README.md` ("Status"): what a program that uses the library ran against other TLS stacks, with
  what was not run. Reported by nim-hsm, a server built on this package, each time on Linux x86-64
  with Nim 2.4.0 and a clean `git archive` of the commit named:
  - 0.1.3: mutual TLS 1.3 with curl and with a Go TLS client, 8 steps, all passed.
  - `bf57e0a` (0.2.0): a Go TLS client agreed X25519MLKEM768 with a server that had
    `enableMlkem768` on; `keyExchangeGroup` gave the group of every connection; the classical
    client and the client that offers no hybrid group agreed a classical group.
  - `3b90de9` (0.3.0): a Python TLS 1.3 client (OpenSSL 3.5) without a certificate completed the
    handshake with `allowNoClientCert` and `peerCert` was empty; a client with a certificate of the
    CA was identified.
  - Not run: the hybrid group with curl; Go and curl clients without a certificate in
    `allowNoClientCert` mode; a certificate of another CA or a denied one in that mode against another
    TLS stack (the tests of this repository cover it); TLS 1.2 in these runs.
- `docs/supported-versions.md`: the row of 0.3.x.

## 0.3.1 (2026-12-14)

A key of another certificate is refused when the identity is set. Found by kubeclient (2026-12-14).

### Fixed
- `setIdentity`, `tlsServerConfig` and `tlsClientConfig` took any private key with any chain
  (EC certificate with an RSA key, with the EC key of another certificate, RSA with an EC key); the
  fault showed in the handshake as an alert 47 ("peer sent fatal alert 47"). The key must now belong
  to the first certificate of the chain: EC by the curve and the public point, RSA by signing with
  the key and verifying with the certificate. A pair that does not fit raises TlsError at once ("the
  private key does not match the certificate"). The line "the chain and the key are checked
  together" of the documentation meant that both are read, not that they are compared: it is true now.
- A program that built such a pair and got away with it (it never used the identity) now gets
  the error. Ed25519 keys are still refused ("unsupported private key").

### Added
- `tests/tidentity.nim`: 8 cases (the pairs that fit, the five kinds of pair that do not, chain
  order, the client and server helpers, the configuration unchanged by a refused pair, input that
  is not PEM). `tests/certs/rsa4096.pem`: a self-signed certificate for the 4096-bit test key. The
  two tests that had used that key with another certificate (`twipe`: the buffer of the key decoder
  grows; `tmemory`: allocation failures in `setIdentity`) now use it with its own: they were
  not weakened, they kept their purpose with a pair that fits.

## 0.3.0 (2026-12-14)

A server can ask for a client certificate and not require one. New API; nothing changes for a
program that does not call it.

### Added
- `allowNoClientCert(c)`: a server that asks for client certificates lets in a client that shows
  none. `peerCert` is empty for it. A certificate that is shown is checked as before: a chain of
  another CA, or one on the deny list, is refused (the engine's own flag would let such a client in;
  `gtls_peer_ok` does not). Sessions of clients without a certificate are not resumed.
- `tests/toptcert.nim`: 15 cases, each of TLS 1.3 and TLS 1.2: the control (refused by default), a
  client without a certificate, with a good one, with a certificate of another CA, with a denied
  one, sessions (a client without a certificate never gets the identity of a client before it),
  the setter. The two cases of a bad certificate fail when `gtls_peer_ok` is made to accept a chain
  that was sent (checked by hand).

### Changed
- `parsePeerCert` of an empty input is not `authenticated` (it was: an input that is not a
  certificate gives an identity with `certDer` and `fingerprint` only). Nothing reached it before.

## 0.2.0 (2026-12-14)

The key-exchange group of a connection can be read, and the post-quantum hybrid group
X25519MLKEM768 can be turned on and required. New API; nothing changes for a program that does
not call it.

### Added
- `enableMlkem768(c)`: the hybrid key exchange X25519MLKEM768 (TLS 1.3), offered and preferred.
  Off by default, like the engine's own setting. About 22 KiB of memory for each connection while
  it is on, wiped after the handshake.
- `requireHybridGroup(c)`: turns it on, and a session that did not agree it fails in `checkPeer`
  (a TLS 1.2 session too: it has no hybrid group).
- `keyExchangeGroup(t)` and `KeyExchangeGroup`: the group agreed (x25519, secp256r1, secp384r1,
  secp521r1, X25519MLKEM768), for an audit line.
- `tests/tgroup.nim`: 17 cases (default groups, both ends on, one end only, client certificate,
  TLS 1.2 only, resumption, 30 sessions in a row, the requirement from each end, TLS 1.2 refused,
  the requirement not lowered, setters refused once in use).
- Not run: interoperability of the hybrid group with another TLS implementation; the groups
  SecP256r1MLKEM768 and SecP384r1MLKEM1024 (the engine does not have them).

## 0.1.11 (2026-12-14)

Documents only. No change of the code or the API.

### Changed
- `docs/roadmap.md`: "ALPN that accepts a client with none" moved from "Next" to "Considered and
  not done": requiring ALPN is the defence against ALPACA.

## 0.1.10 (2026-12-14)

Documents only. No change of the code or the API.

### Changed
- `docs/roadmap.md`: one more item under "Next", asked for by the same server: a mode in which the
  server asks for a client certificate and does not require one. Nothing is promised for a
  version or a date.

## 0.1.9 (2026-12-14)

Documents only. No change of the code or the API.

### Changed
- `docs/roadmap.md`: two items under "Next", asked for by a server built on the package: the
  key-exchange group of a connection with a setting for the hybrid groups only, and ALPN that
  accepts a client that offers none. Nothing is promised for a version or a date.

## 0.1.8 (2026-12-12)

CI on arm64. No change of the code or the API.

### Added
- The job "tests (arm64, plain)" runs `nimble test` (plain and `-std=c99`) and "tests (arm64,
  asan)" runs `nimble asan` with clang, both on `ubuntu-24.04-arm` and both part of "CI result".
  Nim 2.4.0 for arm64 comes from `tools/install_nim_arm64.py` (standard library only; the SHA-256
  is checked before unpacking). First run 2026-12-12: 9 programs, 76 cases (plain) and 75 cases
  (asan), 0 with problems. On that CPU BearSSL picks other code than on x86-64:
  `br_aes_ct64_ctr_vtable` for AES (no AES-NI), `br_ghash_ctmul64`, `br_chacha20_ct_run`,
  `br_poly1305_ctmulq`, `br_ec_p256_m64`; `tests/tcryptoimpl.nim` passes with them.
- Not run on arm64: coverage and lint (x86-64 only), interoperability with other TLS
  implementations.

## 0.1.7 (2026-12-12)

Tests only. No change of the API or of what a program built without `-d:gtlsProbe` does.

### Added
- `tests/tmultimsg.nim`: a KeyUpdate after one or two tickets in the same record, asking nothing
  and asking for an answer, with AES-GCM and ChaCha20-Poly1305: the client changes its keys, answers
  when asked, and data goes both ways under the new keys. A message after a KeyUpdate in the same
  record is refused (BR_ERR_UNEXPECTED, "TLS error 10"). `ticketRecord` takes `keyUpdate` for it
  and changes the sending key of the server end the way a real sender would. Against the previous
  pin (BearSSL v0.6.1-tls13.2) every KeyUpdate case fails, and with the current pin they pass:
  2026-12-12. This closes the "not run" of 0.1.6.

## 0.1.6 (2026-12-12)

A test for the stall that 0.1.3 fixed. No change of the API or of what a program built without
`-d:gtlsProbe` does.

### Added
- `tests/tmultimsg.nim`: a client takes one record that holds 1, 2, 3 or 8 NewSessionTicket
  messages (RFC 8446, section 5.1; grpc-java sends two), also when the record arrives in pieces
  of 1, 7 or 64 bytes, with AES-GCM and with ChaCha20-Poly1305, and then still takes data both
  ways and a second such record; one ticket per record (what OpenSSL sends) is the control. The
  record is made with the sending keys of the server end of the session by a probe of gtls.c
  (`ticketRecord`, only with `-d:gtlsProbe` and `-DGTLS_PROBE`, like `implementationOf`). Run
  against the previous pin (nim-bearssl 167852d, BearSSL v0.6.1-tls13.2) it fails in every case
  with more than one ticket, and the control passes: 2026-12-12.

## 0.1.5 (2026-12-10)

Documents only. No change of the code or the API; the last release with files is still 0.1.3.

### Changed
- The README shows the OpenSSF Best Practices badge of the project
  ([17956](https://www.bestpractices.dev/projects/17956)).
- `docs/roadmap.md` says that the four items under "Next" are intended for the twelve months from
  2026-12-10, and that the post-quantum key exchange is already in the pinned BearSSL fork.
- `docs/supported-versions.md` lists 0.1.5.

## 0.1.4 (2026-12-10)

Documents only. No change of the code or the API; the last release with files is still 0.1.3.

### Changed
- `docs/verifying-releases.md` records the first real run of the release checks (0.1.3).
- `docs/supported-versions.md` says that 0.1.3 was released as files and what 0.1.4 is.

## 0.1.3 (2026-12-09)

A TLS 1.3 client no longer stalls against a server that sends two NewSessionTicket messages in one
record. No change of the API.

### Fixed
- The pin is now zystem/nim-bearssl ce8ff94 (0.3.1.4, BearSSL release v0.6.1-tls13.4). Before it, the
  engine read the first handshake message of a record after the handshake and then took no more
  input: `pushRecords` returned 0 for ever, with no error. grpc-java (Netty) sends two tickets in
  one record, so a client of this package stalled against it in TLS 1.3 (TLS 1.2 was not affected;
  found by nimgrpc's interoperability run on 2026-12-09). The BearSSL fix has its own test, with
  two tickets in one record and with messages split across records.
- The release also brings in BearSSL v0.6.1-tls13.3: X25519MLKEM768, off by default.

## 0.1.2 (2026-12-09)

The first release with files: a signed source archive, an SBOM and a VEX document. No change of the
API or of what the library does.

### Added
- `docs/`: an index by task and kind of page, the API reference (every exported name), a how-to for
  blocking sockets with `examples/socket.nim`, troubleshooting by message, an FAQ, the architecture,
  the threat model, the assurance case, the production checklist, building and the dependencies,
  the security policies, supported versions, upgrading, the roadmap, making and verifying a release.
- `tests/tdocs.nim`: every exported name has a line in `docs/api.md`, every message of the code one
  in `docs/troubleshooting.md`, every page of `docs/` is in the index, every relative link of the
  documents points to a file. `tests/texample.nim` also runs `examples/socket.nim` and compares its
  output with the how-to.
- `nimble coverage` (`tools/coverage.py`): statement coverage of the library by the tests, with
  gcov; the CI fails under 80% (90.7% on 2026-12-09).
- Workflows: CodeQL on gtls.c (`tools/build_gtls.py` builds it alone with `-Werror`), the DCO check
  of every commit (`tools/check_dco.py`), Dependency Review, Scorecard, and the release
  (`tools/release_files.py`: archive, SBOM, VEX; keyless signatures and build provenance).
- `CONTRIBUTING.md`, `GOVERNANCE.md` (two maintainers), `CODE_OF_CONDUCT.md`, `DCO.md`; `SECURITY.md`
  with the timeframe of disclosure and what is supported; `vex/bearssl_tls.openvex.json`.

## 0.1.1 (2026-12-09)

### Added
- CI (`.github/workflows/ci.yml`): `nimble test` with Nim 2.2.12 and 2.4.0, `nimble asan` and
  `nimble lint`, on every pull request and push to `main`; the JUnit XML is kept as an artifact.
  The job `CI result` passes only when all of them pass, and branch protection on `main` requires
  it. Dependabot moves the pinned actions.
- `tests/tversion.nim`: the version in `bearssl_tls.nimble` is the newest one here.

### Fixed
- `gtls.c` asks for POSIX (`_POSIX_C_SOURCE 200809L`) before its includes. Under a strict
  `-std=c99`, which the yyjson package puts on every C file of a program, `strdup` and
  `clock_gettime` were not declared: `strdup` was taken to return an int, its pointer was cut to
  32 bits, and `addTrustedCa` crashed (SIGSEGV). Found with nim-kubeclient, which uses yyjson.
  `nimble test` now runs the tests a second time with `--passC:-std=c99`; without the fix
  `tengine` crashes there.
- A client that allows only TLS 1.3 (`setVersions(tls13, tls13)`) can connect. The fork's client
  compared the ServerHello's legacy version 0x0303 with its minimum 0x0304 and gave up; fixed in
  zystem/BearSSL 9e06e87. The pin is now zystem/nim-bearssl 167852d (0.3.1.2, BearSSL release
  v0.6.1-tls13.2). nim-bearssl raises its version with each move of BearSSL: nimble does not see a
  submodule, so an install of a newer commit kept older C sources where 0.3.1 was installed.

## 0.1.0 (2026-12-08)

### Added
- The package, taken out of [nimgrpc](https://github.com/zystem/nimgrpc) (its `gtls.c`,
  `nimgrpc/tls/tls` and `nimgrpc/tls/peerid` at revision 91576a7, 2026-12-08), so that other
  programs share the TLS layer.
- TLS 1.3 next to 1.2, on the BearSSL fork with TLS 1.3 (zystem/BearSSL 36bfe17, through
  zystem/nim-bearssl 33b8f42). `setVersions` chooses the range of a configuration (default 1.2 to
  1.3); `TlsConn.version` says which one a connection uses.
- ALPN chosen for each connection: `newClientTls(config, name, alpn)` and
  `newServerTls(config, alpn)`; an empty list means no ALPN. `TlsConn.alpn` says which protocol was
  agreed. In nimgrpc it was always `h2`.
- Test results as JUnit XML (`build/junit/<run>/<program>.xml`), checked by
  `tools/check_junit.py`; `tests/tengine.nim` (versions, ALPN, names, client certificates and
  resumption with 1.3 and 1.2, in memory); `tests/texample.nim` (the README's try-it).

### Known problems
- A client that allows only TLS 1.3 cannot connect (fixed in 0.1.1).
