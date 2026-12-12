# Assurance case

Explanation: why we think bearssl_tls meets its security requirements, with the evidence for each
claim. The requirements come from the [threat model](threat-model.md).

## The claim

A program that uses bearssl_tls as [api.md](api.md) describes gets a TLS 1.2 or 1.3 channel that a
network attacker can neither read nor change undetected, to a peer authenticated by its
certificate; and the package does not leave the secrets it holds in memory it frees.

## Secure design principles

| Principle | How | Evidence |
|---|---|---|
| Economy of mechanism | One C file of policy over BearSSL; no I/O, no threads, no clock of its own for timeouts | [src/bearssl_tls/gtls.c](../src/bearssl_tls/gtls.c), about 1 400 lines |
| Fail-safe defaults | A client must have trust anchors; the server name is checked; only ECDHE suites with AEAD ciphers; TLS 1.2 or newer; MD5 and SHA-1 refused in certificate signatures; RSA keys under 2048 bits refused in certificates | `gtls_client_new`, the suite lists and `br_x509_minimal_set_*` calls in gtls.c; `tests/tengine.nim` |
| Complete mediation | Every `pushApp` and `pullApp` checks that the peer is verified; a failed peer stays failed | `settle`, `checkPeer` in [src/bearssl_tls.nim](../src/bearssl_tls.nim); the ALPN and client-certificate tests of `tests/tengine.nim` ("no common protocol: both ends fail", "a client without a certificate is refused") |
| Least privilege | The package opens nothing, reads no file and no environment variable | the code; [api.md](api.md) |
| Least common mechanism | A configuration is frozen before it is shared; a connection is driven by one thread | gtls.c's header comment; `tests/tengine.nim` (setters after use raise) |
| Open design | All of it is public; the security rests on the keys only | this repository, the BearSSL fork |

## Common weaknesses and what answers them

| Weakness | Answer | Evidence |
|---|---|---|
| Memory errors in C (CWE-119, -416, -787) | Bounded buffers; every test runs under AddressSanitizer, UndefinedBehaviorSanitizer and LeakSanitizer on every pull request; CodeQL analyses gtls.c; gtls.c builds with `-W -Wall -Werror` | `nimble asan`, `.github/workflows/ci.yml`, `.github/workflows/codeql.yml`, `tools/build_gtls.py` |
| Secrets left in freed memory (CWE-226, -244) | `secure_zero` through a volatile pointer before every `free` of a key, session or buffer | `tests/tmemory.nim` (no key and no plaintext in a freed block), `tests/twipe.nim` |
| Timing side channels (CWE-208) | BearSSL's constant-time implementations; session ids compared in constant time | `tests/tcryptoimpl.nim` (the primitives a connection uses are the constant-time ones), `ct_eq` in gtls.c |
| Improper certificate validation (CWE-295) | BearSSL's X.509 minimal engine with the name check, plus the IP-address check, the deny list and client certificate checks of gtls.c | `tests/tengine.nim` ("names", "client certificates"), `tests/tpeerid.nim` |
| Undeclared functions under a strict C standard | `_POSIX_C_SOURCE` before the includes; the tests run again under `-std=c99` | `nimble test` (the `c99` run) |
| Input validation of the program's data (PEM, ALPN names, versions, fingerprints) | Checked, refused with a message, the configuration unchanged on error | [troubleshooting.md](troubleshooting.md); `tests/tengine.nim` |

## Hardening

- The tests run under the sanitizers on every change, and their statement coverage of the library
  is measured and must stay at 80% or more (`nimble coverage`, the `coverage` job).
- The package adds no compiler flags of its own; a program passes its hardening flags (for
  example `--passC:"-fstack-protector-strong -D_FORTIFY_SOURCE=2"` with `-d:release`), and they
  reach gtls.c and BearSSL as well ([production.md](production.md)).
- No dynamic allocation in the BearSSL engine; gtls.c allocates when a connection is made and
  frees (after wiping) when it is freed.

## What is not claimed

- No external audit of this package has been made. The code came from nimgrpc, where it was
  reviewed by its author and fixed after findings (wiping that the optimizer dropped, found
  2026-11-21).
- The fork's TLS 1.3 code is newer and less tested by others than upstream BearSSL.
- Platforms other than Linux x86-64 and arm64 are not tested in CI.
