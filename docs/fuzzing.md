# Fuzzing

How-to: build and run the fuzz targets, and what runs when. Which targets exist is in the table.

A fuzz target feeds bytes that a program made up to a reader of bytes a stranger sends, and checks
that nothing breaks (a crash, a read past the end, a leak, an undefined operation) and that what
the reader promises still holds. The aim is the faults, not a score.

## The targets

| Target | Reads | Checks | Seed corpus |
|---|---|---|---|
| `peer_cert` ([fuzz/peer_cert.nim](../fuzz/peer_cert.nim)) | `parsePeerCert`: the DER certificate a client sends | the certificate and its SHA-256 come back unchanged; `authenticated` is true exactly when there was an input; no name is empty or has a control character; a commonName is UTF-8; an iPAddress entry is an address; at most 1000 names of a kind | `fuzz/corpus/peer_cert/`: the three certificates of `tests/certs/ident` and an empty input |

This is the weak form of fuzzing where the target checks the promises of the page, not that a name
is the one in the certificate: a differential target against another X.509 reader would. Not
covered yet: the records and messages of the handshake (the engine fed with a stranger's bytes),
tickets and session data from the peer ([roadmap.md](roadmap.md)). Until then those readers are
covered by the ordinary tests only.

## Build and run a target by hand

Needs clang with libFuzzer (not gcc), Nim 2.4.0 and the dependencies (`nimble install -d -y`).
On Linux read `/proc/sys/vm/mmap_rnd_bits` first: above 28 an AddressSanitizer binary can crash at
start ([building.md](building.md)).

```sh
python3 -I tools/fuzz.py build peer_cert
python3 -I tools/fuzz.py run peer_cert --seconds 60
python3 -I tools/check_junit.py build/fuzz/junit peer_cert
```

`run` prints one line and `check_junit.py` the verdict from the XML:

```text
fuzz peer_cert: ok; 486343 runs in 21 s
peer_cert: 1 cases, 0 failed, 0 skipped: ok
junit: 1 programs, 1 cases, 0 with problems
```

(Those are the numbers of a 20 s run on 2026-12-16; yours differ.) New inputs are kept in
`build/fuzz/corpus/peer_cert/`, a crash in `build/fuzz/crashes/peer_cert/`, the result in
`build/fuzz/junit/peer_cert.xml`. The exit code is the verdict, and a missing or unfinished result
file fails too. `python3 -I tools/fuzz.py seeds` writes the seed corpus again from `tests/certs`.

## What runs when

| Where | When | How long | Does |
|---|---|---|---|
| `ci.yml`, job `fuzz` | every pull request and push to `main`; part of "CI result" | 60 s per target | replays the corpus and the saved findings, fuzzes, checks the JUnit XML |
| `cflite_pr.yml` | every pull request that changes more than documents | 300 s | [ClusterFuzzLite](https://google.github.io/clusterfuzzlite/), mode `code-change`, AddressSanitizer; a finding goes to the code-scanning page |
| `cflite_batch.yml` | Wednesdays 03:41 UTC, and by hand | 3600 s per sanitizer (address, undefined) | ClusterFuzzLite, mode `batch` |

Everything runs on GitHub Actions, none of it on a laptop. The corpus and the crashes of the job
`fuzz` are kept as the artifact `fuzz-peer_cert`. The corpus of ClusterFuzzLite is not kept between
runs: that needs a repository of its own and a token, and it is not set up, so each run starts
from the seed corpus.

`.clusterfuzzlite/` has the image (`Dockerfile`, the base pinned by digest, Nim 2.4.0 from
nim-lang.org checked against its SHA-256 by `tools/install_nim_x64.py`) and `build.sh`, which only
calls `tools/fuzz.py cfl`.

## A finding becomes a test

A crash is a fault: mend the code, never the check (no suppression, no shorter timeout, no
`detect_leaks=0`). Then copy the input that crashed to `fuzz/crashes/peer_cert/` (create the
directory) under a name that says what it was. `run` replays that directory before it fuzzes, so the
fault cannot come back unnoticed. The same goes for a fault that a person finds by hand.

## What was and was not run

Run on 2026-12-16, Linux x86-64, clang 18, Nim 2.4.0: `peer_cert` built and fuzzed for 91 s
(1 778 940 runs, no finding); a copy of the target with a wrong promise stopped at once on the
empty input (so the target does catch a broken promise); the target built by the `compile` of the
ClusterFuzzLite image under AddressSanitizer and under UndefinedBehaviorSanitizer and run for
200 000 inputs each, no finding.

Not run: the three workflows on GitHub (they run for the first time with the change that adds
them); the corpus kept between runs; Linux arm64; a run of hours.
