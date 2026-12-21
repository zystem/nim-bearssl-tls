# Fuzzing

How-to: build and run the fuzz targets, and what runs when. Which targets exist is in the table.

A fuzz target feeds bytes that a program made up to a reader of bytes a stranger sends, and checks
that nothing breaks (a crash, a read past the end, a leak, an undefined operation) and that what
the reader promises still holds. The aim is the faults, not a score.

## The targets

| Target | Reads | Checks | Seed corpus |
|---|---|---|---|
| `peer_cert` ([fuzz/peer_cert.nim](../fuzz/peer_cert.nim)) | `parsePeerCert`: the DER certificate a client sends | the certificate and its SHA-256 come back unchanged; `authenticated` is true exactly when there was an input; no name is empty or has a control character; a commonName is UTF-8; an iPAddress entry is an address; at most 1000 names of a kind | `fuzz/corpus/peer_cert/`: the three certificates of `tests/certs/ident` and an empty input |
| `server_records` ([fuzz/server_records.nim](../fuzz/server_records.nim)) | a server session fed with the bytes of a client (`pushRecords`), in eight configurations: TLS 1.3 only, 1.2 only, both; client certificate required or allowed to be missing; hybrid key exchange on or required; ALPN or none | nothing crashes and every loop ends; the engine never takes more than it is given; a closed connection takes nothing; a failed peer stays failed; no plaintext comes out of, and none goes into, a session that is not verified; only `TlsError` comes out | `fuzz/corpus/server_records/`: the first flight (ClientHello) that a real client sends to each configuration, with and without ALPN |
| `client_records` ([fuzz/client_records.nim](../fuzz/client_records.nim)) | a client session fed with the bytes of a server (`pushRecords`), in eight configurations (TLS 1.3 only, 1.2 only, both, with a client certificate, hybrid key exchange on or required), with or without ALPN, and with a server name that is not the one in the certificate | the same as `server_records`, and the one that matters most: the handshake never finishes (the bytes are not the answer of a server that holds a key our CA certified, so a client that finished would have accepted a server it could not know) | `fuzz/corpus/client_records/`: the answer of a real server to a real client, for each configuration, with and without ALPN |

Weak forms, said plainly. `peer_cert` checks the promises of the page, not that a name is the one in
the certificate: a differential target against another X.509 reader would. `server_records` reaches
what a plaintext ClientHello reaches and what the server does with a flight that does not fit; it
cannot make the encrypted part of a TLS 1.3 handshake or the Finished messages of TLS 1.2, because
the bytes are not made with the keys of that session (a handshake between two sessions, with its
records changed on the way, is `tests/tfuzz.nim`'s part, which is not part of this repository yet).
`client_records` reaches, in TLS 1.2, the ServerHello, the Certificate (the X.509 reader and the
chain check) and the key exchange; in TLS 1.3 only the ServerHello, the rest being encrypted. Not
covered yet: tickets and session data from the peer ([roadmap.md](roadmap.md)). Until then those readers are covered by the ordinary tests only.

The first byte of a `server_records` or `client_records` input picks the configuration (bits 0-2) and
ALPN (bit 3), for the client also a wrong server name (bit 4); the second the size of the pieces the rest is handed over in (0: all at once). `python3 -I tools/fuzz.py
seeds` writes the seeds; a client's random bytes differ at each run, so the files change then.

## Build and run a target by hand

Needs clang with libFuzzer (not gcc), Nim 2.4.0 and the dependencies (`nimble install -d -y`).
On Linux read `/proc/sys/vm/mmap_rnd_bits` first: above 28 an AddressSanitizer binary can crash at
start ([building.md](building.md)).

```sh
python3 -I tools/fuzz.py --seconds 60 --corpus build/fuzz/corpus --crashes build/fuzz/crashes --junit build/fuzz/junit/fuzz.xml
python3 -I tools/fuzz.py verify build/fuzz/junit/fuzz.xml --seconds 60
python3 -I tools/check_junit.py build/fuzz/junit fuzz
```

This is the one entry point (the same flags in every fuzzing repository of the maintainer; a runner
calls it). It runs `nimble install --depsOnly`, builds the three targets, divides the seconds among
them (20 s each here), and prints one line for each target and the verdict (the numbers are those of
a 60 s run on 2026-12-20; yours differ, and the first run also prints the build's messages):

```text
fuzz client_records: ok; 13834 runs, 21.1 of 20 s, corpus 164 files
fuzz peer_cert: ok; 438747 runs, 21.2 of 20 s, corpus 182 files
fuzz server_records: ok; 41419 runs, 21.1 of 20 s, corpus 192 files
fuzz: ok
fuzz verify: 3 cases, 0 problems
fuzz: 3 cases, 0 failed, 0 skipped: ok
junit: 1 programs, 3 cases, 0 with problems
```

- `--corpus DIR`: a folder that outlives the run, `DIR/<target>/` for each target. An empty folder is
  filled from `fuzz/corpus/<target>/` (the seeds). At the end the corpus is merged (libFuzzer
  `-merge=1`), so only the inputs that add coverage stay.
- `--crashes DIR`: a crash is written to `DIR/<target>/`. The saved findings of
  `fuzz/crashes/<target>/` are replayed first.
- `--junit FILE`: a case for each target with the properties `seconds_requested`, `seconds_measured`,
  `execs` and `corpus_files`. The exit code is 0 only if no target failed and each one measured at
  least 90 % of its seconds; a missing or unfinished file fails `check_junit.py` too.
- `--cache DIR` (optional): a folder that outlives the run but may be wiped at any time (a wiped
  folder only makes the next run slower). The packages nimble fetches (`NIMBLE_DIR` and the `HOME` of the
  run are set inside it), the Nim cache and the built targets go there and nowhere else: not into
  `--corpus` and not into the real `HOME`. Without it the targets are built in `build/fuzz/` and nimble uses
  its usual folder. The packages are fetched before the fuzzing starts and never during it.
  Run on 2026-12-20 with an empty `HOME`: `HOME` stayed empty, 76 MiB in the cache (30 s run).
- `--seconds N` is for all targets together and must be at least 3.
- The run stops when `vm.mmap_rnd_bits` is above 28 (see "Nim projects: AddressSanitizer" in the
  maintainer's rules: an old AddressSanitizer runtime then crashes at start now and then). If the
  file cannot be read, the run says that the check did not run.

The older forms stay: `build <target>`, `run <target> [--seconds N] [--corpus DIR]` (a working copy
in `build/fuzz/`, one JUnit file for the target), `seeds` (writes the seed corpus again from
`tests/certs`) and `cfl` (the build step of ClusterFuzzLite).

## What runs when

| Where | When | How long | Does |
|---|---|---|---|
| `ci.yml`, job `fuzz` | every pull request and push to `main`; part of "CI result" | 180 s in all (60 s per target) | `tools/fuzz.py --seconds 180 ...`: replays the saved findings, fuzzes, checks the JUnit XML |
| `cflite_pr.yml` | every pull request that changes more than documents | 300 s | [ClusterFuzzLite](https://google.github.io/clusterfuzzlite/), mode `code-change`, AddressSanitizer; a finding goes to the code-scanning page |
| `cflite_batch.yml` | by hand only (the weekly run is on Buildbot through `tools/fuzz.py`) | 3600 s per sanitizer (address, undefined) | ClusterFuzzLite, mode `batch` |

Everything runs on GitHub Actions, none of it on a laptop. The corpus and the crashes of the job
`fuzz` are kept as the artifact `fuzz-targets`. The corpus of ClusterFuzzLite is not kept between
runs: that needs a repository of its own and a token, and it is not set up, so each run starts
from the seed corpus.

`.clusterfuzzlite/` has the image (`Dockerfile`, the base pinned by digest, Nim 2.4.0 copied
from `ghcr.io/zystem/nim-upstream`, pinned by digest) and `build.sh`, which only
calls `tools/fuzz.py cfl`.

## A finding becomes a test

A crash is a fault: mend the code, never the check (no suppression, no shorter timeout, no
`detect_leaks=0`). Then copy the input that crashed to `fuzz/crashes/<target>/` (create the
directory) under a name that says what it was. `run` replays that directory before it fuzzes, so the
fault cannot come back unnoticed. The same goes for a fault that a person finds by hand.

## What was and was not run

Run on 2026-12-16, Linux x86-64, clang 18, Nim 2.4.0:
- `peer_cert` built and fuzzed for 91 s (1 778 940 runs, no finding); a copy with a wrong promise
  stopped at once on the empty input.
- `server_records` built and fuzzed for 121 s (141 718 runs, no finding), then 20 s with a wrong
  promise (the handshake must finish), which it caught at once.
- Two faults of the target itself were mended on the way, not in the library: `close` is a
  half-close (BearSSL waits for the peer's close_notify), so only a connection that `isClosed` must
  take nothing; and the targets are built with `-d:useMalloc`, because the allocator of Nim is
  invisible to LeakSanitizer and C memory held only by Nim objects looked lost.
- `client_records` built and fuzzed for 121 s (45 102 runs, no finding), then 20 s with a wrong
  promise (the handshake must finish), which it caught at once.
- Three targets built by the `compile` of the ClusterFuzzLite image under AddressSanitizer and
  UndefinedBehaviorSanitizer; `peer_cert` and `server_records` ran 200 000 inputs each (the
  earlier run), `client_records` 20 000 under each sanitizer, no finding.

Not run: the workflows on GitHub with `client_records` (they run for the first time with the change
that adds it); the corpus kept between runs; Linux arm64; a run of hours.
