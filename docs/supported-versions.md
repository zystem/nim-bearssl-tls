# Supported versions

Reference: which releases get fixes, and what they run on. The rule is in
[SECURITY.md](../SECURITY.md), "What is supported": the **latest release** gets every fix; the
**previous minor release** gets fixes for High and Critical problems for 30 days after the next
minor; anything older gets none.

## Releases

| Release | Date | Status |
|---|---|---|
| **0.3.23** | 2026-12-20 | supported: the latest release (only a signed tag `v0.3.23`, no files: [releasing.md](releasing.md)); the API and the code of a normal build are those of 0.3.4; adds, since 0.3.19, one entry point for fuzzing, a release as a signed tag, and the checks of the tag (`tools/check_tag.py`, the workflow `tag.yml`) |
| 0.3.19 | 2026-12-19 | released as files (signed tag `v0.3.19`; the last one with files); the same API and code; adds, since 0.3.14, dudect (EC P-256 and RSA 2048) and tlsfuzzer (33 scripts against a server made with this package), as tests and documents: use 0.3.23 |
| 0.3.14 | 2026-12-17 | released as files (signed tag `v0.3.14`); the same API and code; adds the Wycheproof vectors of key shares, the TIMECOP run and the fuzz targets: use 0.3.23 |
| 0.3.10 | 2026-12-16 | released as files (signed tag `v0.3.10`); the same API and library code; adds the fuzz targets and ClusterFuzzLite: use 0.3.23 |
| 0.3.4 | 2026-12-14 | released as files (signed tag `v0.3.4`); new API since 0.1.3 (`allowNoClientCert`; `keyExchangeGroup`, `enableMlkem768`, `requireHybridGroup`); the library code is the same in 0.3.23: use 0.3.23 |
| 0.3.22, 0.3.21, 0.3.20, 0.3.18, 0.3.17, 0.3.16, 0.3.15, 0.3.13, 0.3.12, 0.3.11, 0.3.9, 0.3.8, 0.3.7, 0.3.6, 0.3.5 | 2026-12-14 to 2026-12-20 | not released as files (versions on `main` only): use 0.3.23 |
| 0.3.3, 0.3.2, 0.3.1, 0.3.0, 0.2.0 | 2026-12-14 | not released as files (versions on `main` only): use 0.3.23 |
| 0.1.11, 0.1.10, 0.1.9, 0.1.8, 0.1.7, 0.1.6, 0.1.5, 0.1.4 | 2026-12-10 to 2026-12-14 | on `main` only, documents, tests and CI only, not tagged: the code is that of 0.1.3 |
| 0.1.3 | 2026-12-09 | the previous minor release (files, signed tag `v0.1.3`): fixes for High and Critical problems for 30 days after 0.3.4, the first release of the 0.3 minor (until 2027-01-13; the date moves if the tag is made on another day), then none |
| 0.1.2, 0.1.1, 0.1.0 | 2026-12-09, 2026-12-09, 2026-12-08 | not released as files (versions on `main` only): use 0.1.3 |

## What it runs on

| | Tested in CI | Expected to work, not tested |
|---|---|---|
| Nim | 2.2.12, 2.4.0 | later 2.x |
| OS and CPU | Linux x86-64 (Ubuntu 24.04); Linux arm64 (Ubuntu 24.04: the tests and the sanitizers, with Nim 2.4.0 only) | other Linux CPUs, other POSIX systems with pthreads |
| C compiler | gcc 13 (tests, sanitizers on x86-64), clang (sanitizers on arm64), the compiler of the runner | other versions of clang |
| nim-bearssl | the fork zystem/nim-bearssl at the pinned commit (0.3.1.4) | — |
| BearSSL | the fork zystem/BearSSL, release v0.6.1-tls13.4 | — |

Windows is not supported: gtls.c uses POSIX threads and `clock_gettime`.

This page is updated by each release ([releasing.md](releasing.md)).
