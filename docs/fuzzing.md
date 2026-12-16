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
python3 -I tools/fuzz.py build peer_cert        # or server_records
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
