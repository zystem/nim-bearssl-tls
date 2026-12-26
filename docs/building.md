# Building and the dependencies

How-to: get the dependencies, build, and run the checks, from a fresh checkout. What the
dependencies are and how they are chosen is at the end.

## What you need

- Nim 2.2.12 or later with nimble (CI: 2.2.12 and 2.4.0).

**Where CI gets Nim.** Nim 2.4.0 comes from the owner's mirror image `ghcr.io/zystem/nim-upstream`
(pinned by digest), which `tools/install_nim.py` copies out with docker: nim-lang.org is not asked,
so an outage of that site cannot stop a run (it did stop the first one of dudect, 2026-12-25). Nim
2.2.12, the oldest one of the matrix, is not in the mirror and still comes from nim-lang.org.
- A C compiler (CI: gcc 13 on Ubuntu 24.04). `CC`, `CFLAGS` and `LDFLAGS` are honoured: Nim reads
  them with `--cc:env`, and `tools/build_gtls.py` reads `CC` and `CFLAGS`.
- For `nimble coverage`: Python 3 and `gcov` of the same gcc. For `nimble asan`: gcc or clang with
  the sanitizers, and `vm.mmap_rnd_bits` of 28 or less (see below).

**arm64.** nim-lang.org has no Nim binary for Linux arm64. CI uses Nim 2.4.0 built from its source
by [zystem/Nim](https://github.com/zystem/Nim) (release `arm64-nim-2.4.0`); `tools/install_nim_arm64.py`
downloads it, checks its SHA-256 and puts it on the PATH. The sanitizers there run with
`BEARSSL_TLS_FLAGS=--cc:clang`: gcc's AddressSanitizer on that runner stops catching
stack-use-after-return after some thousand calls (measured 2026-12-03), so a gcc run would pass
without checking.

**Static analysis.** `python3 -I tools/run_nim_analyzer.py` runs nim-analyzer (docker, image pinned
by digest, its own Nim 2.4.2) on `src/bearssl_tls.nim` after `nimble install -d -y`; it writes
`build/analyzer/nim-analyzer.sarif` and `build/junit/analyzer/nim-analyzer.xml`. Exit 0 means no
finding at or above `warning`. CI runs it as `.github/workflows/analyzer.yml`.

## Steps

```sh
git clone https://github.com/zystem/nim-bearssl-tls && cd nim-bearssl-tls
nimble install -d -y      # the pinned nim-bearssl fork, with BearSSL inside it
nimble test               # every test program, plain and under -std=c99
```

`nimble test` ends with lines like these (one per program and run, cut here):

```text
tengine: 35 cases, 0 failed, 0 skipped: ok
...
junit: 12 programs, 118 cases, 0 with problems
```

Each program writes JUnit XML to `build/junit/<run>/<program>.xml`, and `tools/check_junit.py`
reads it with an XML parser: a missing or unclosed file, a failed case or a skipped one fails the
task. The other tasks:

| Command | Does |
|---|---|
| `nimble asan` | the tests under AddressSanitizer, UndefinedBehaviorSanitizer and LeakSanitizer (`twipe` skips there: it wraps `free`, which the sanitizer owns; `nimble test` runs it) |
| `nimble lint` | `nim check` of every file with all warnings and the style check: nothing may be reported |
| `nimble coverage` | statement coverage of `src/` by the tests (gcov); fails under 80% |
| `python3 tools/build_gtls.py` | gtls.c alone with `-std=c99 -W -Wall -Werror` (what CodeQL analyses) |

Before `nimble asan` on Linux read `/proc/sys/vm/mmap_rnd_bits` (root may be needed): above 28 an
AddressSanitizer binary of an older libasan crashes at start now and then. The cure is
`sysctl vm.mmap_rnd_bits=28` as root; the CI does it on its runner.

Debug information: a plain `nim c` keeps it (`--debugger:native` adds the Nim lines); only a
program's own release build strips it, if it chooses to.

## Without a network

Point Nim at checkouts instead of nimble: `--path:` the `src` of this repository, and
`NIM_BEARSSL` (read by `config.nims`) or `--path:` a checkout of
[zystem/nim-bearssl](https://github.com/zystem/nim-bearssl) at the pinned commit, with its
submodule (`git submodule update --init`).

## Dependencies

| Dependency | How it is chosen | How it is obtained | How it is tracked |
|---|---|---|---|
| nim-bearssl, fork [zystem/nim-bearssl](https://github.com/zystem/nim-bearssl) | the only Nim dependency: it compiles BearSSL into the program | nimble, from the commit in `bearssl_tls.nimble` (`requires "https://github.com/zystem/nim-bearssl#<commit>"`) | the pin is moved by hand, in a pull request, to a commit that carries a BearSSL release; the fork's version rises with each BearSSL move (0.3.1.4 = BearSSL v0.6.1-tls13.4), so two pins never share a version |
| BearSSL, fork [zystem/BearSSL](https://github.com/zystem/BearSSL) | upstream BearSSL has no TLS 1.3 | a git submodule of nim-bearssl (`bearssl/csources`) | its releases are signed and attested; their notes say what changed and which releases are supported |
| Nim standard library | — | with Nim | the Nim versions of CI |
| GitHub Actions of the workflows | — | pinned by commit in `.github/workflows/` | Renovate opens pull requests (`renovate.json`, Mondays before 6 am) |

A dependency is added only when the package cannot do without it, and only under a permissive
license ([security-policies.md](security-policies.md)). The table above lists them with the
commits they are pinned to; releases after v0.3.19 have no SBOM file.

**Two copies of one version.** Nim picks among the installed copies of a package by version alone,
the first one it finds when two are equal. Every change on `main` of this package therefore comes
with a new version ([CHANGELOG.md](../CHANGELOG.md)), and so does every BearSSL move in the
nim-bearssl fork. Check what a build used in the nimcache's `.json` (`bearssl_tls-<version>`,
`bearssl-<version>`).
