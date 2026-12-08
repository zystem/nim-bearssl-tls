# Changelog

Every change that reaches `main` comes with a new version in `bearssl_tls.nimble` and a section
here (there is no "Unreleased"). Programs pin this package by commit, and Nim picks among the
installed copies of one package by version alone, the first one it finds when two are equal: two
commits with one version would let a program build against either. `tests/tversion.nim` checks
that the version of the newest section is the one in `bearssl_tls.nimble`.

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
