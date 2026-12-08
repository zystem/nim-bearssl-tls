# Changelog

## Unreleased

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

### Fixed
- `gtls.c` asks for POSIX (`_POSIX_C_SOURCE 200809L`) before its includes. Under a strict
  `-std=c99`, which the yyjson package puts on every C file of a program, `strdup` and
  `clock_gettime` were not declared: `strdup` was taken to return an int, its pointer was cut to
  32 bits, and `addTrustedCa` crashed (SIGSEGV). Found with nim-kubeclient, which uses yyjson.
  `nimble test` now runs the tests a second time with `--passC:-std=c99`; without the fix
  `tengine` crashes there.

### Known problems
- A client that allows only TLS 1.3 (`setVersions(tls13, tls13)`) cannot connect: the fork's
  client sends its first record with version 0x0304. Reported to the fork on 2026-12-08; the test
  that shows it fails until the fork is fixed.
