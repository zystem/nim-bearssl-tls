# Constant-time check of the private key (TIMECOP)

How-to: run the check, read its result, and what to do when it fails. What it covers and what it
does not is at the end.

TIMECOP (the method of ctgrind) tells Valgrind that the bytes of a secret are undefined. Valgrind
then reports every branch and every memory address that depends on them, which is what a timing
attack uses. Here the secret is our private key (RSA: p, q, dp, dq, iq; EC: x), and the code that
runs with it is the signing of a TLS handshake: the server's key in TLS 1.2 and TLS 1.3, and a
client's key in mutual TLS.

## Run it

Needs Valgrind (`valgrind --version`), Nim 2.4.0, a C compiler and `nimble install -d -y`.

```sh
python3 -I tools/timecop.py
python3 -I tools/check_junit.py build/timecop/junit timecop
```

The first prints one line for each scenario (cut here to the end):

```text
timecop selftest-leaky: ok (1 reports, 0 s)
timecop selftest-ct-eq: ok (0 reports, 1 s)
timecop tls13-ec: ok (8 reports, 8 dropped as known, 1 s)
timecop tls12-rsa: ok (1 reports, 1 dropped as known, 1 s)
...
timecop: 8 cases, 0 failed; valgrind valgrind-3.22.0
```

(The numbers of 2026-12-17, `-d:release`, gcc, Valgrind 3.22.0.) `--opt O1` builds with `-O1`
instead; both give the same places. One scenario by name: `python3 -I tools/timecop.py tls13-ec`.
The result is `build/timecop/junit/timecop.xml`; the exit code is the verdict, and without
Valgrind the run says "NOT RUN" and fails, it never passes. CI runs it on every pull request (the
job `timecop`, part of "CI result").

## How it works

`gtls.c` built with `-DGTLS_TIMECOP` (only `tests/timecop.nim` does that; a normal build has no
trace of it) marks the bytes of the key undefined when `setIdentity` is done, and declares the
signature and the flag "it worked" public where they leave the key. `tests/timecop.nim` runs a
whole handshake and data in both directions for each scenario: TLS 1.3 and TLS 1.2, with an EC and
with an RSA server key, and with a client key (mutual TLS). `tools/timecop.py` runs each under
Valgrind and reads the XML that Valgrind writes.

Two scenarios are the tool's own test. `selftest-leaky` branches on a secret and must be reported,
so a green run cannot come from a tool that sees nothing. `selftest-ct-eq` runs our `ct_eq` on a
secret and must not be reported.

## The reports that are dropped

[tests/timecop-known.json](../tests/timecop-known.json) lists nine places in BearSSL (function,
file, line) that Valgrind reports and that are by design, each with its reason. They are branches
on whether the key is valid (it always is, for a key we accepted), on the retry of the ECDSA nonce
(probability about 2^-128 for P-256), and on the length of the nonce candidate. The run says how
many it dropped, fails on any other report, and fails on an entry that no run saw, so the list
cannot go stale. A new BearSSL has other line numbers: its reports are new and are read again
before they are allowed. Two things were done to the key for the check and are not hidden:

- the first byte of p and q is declared public, because BearSSL strips the leading zero bytes of
  them to learn their length ("not considered secret", `rsa_i62_priv.c`), and every later line
  would be reported for that one;
- one of the places is a real data dependence, not a validity flag: `br_i31_decode` takes the bit
  length of the nonce candidate from its data, and the rotation loop that follows then runs 8
  instead of 9 words when the top 8 bits of a P-256 candidate are zero (1 signature in 256, one
  loop turn). The reason in the list says so; it was told to BearSSL as an observation.

## When it fails

A report is a branch or an address that depends on the key. Read the stack it prints (the top is
the place, then who called it). If the place is in `gtls.c`, mend it: no branch and no index on a
secret, a compare with `ct_eq`. If it is in BearSSL, it is BearSSL's to fix; do not add it to the
list until its reason is understood and written. Never lower the check (no suppression file, no
option that turns a part of Valgrind off).

## What it covers and what it does not

Covers: our long-term private key in the code that signs with it, as the handshakes run it, in the
implementations that BearSSL picks here (i31 and i62 arithmetic; `tests/tcryptoimpl.nim` checks the
choice), and our `ct_eq`.

Does not cover: the ephemeral keys, the shared secret and the record keys (the engine makes them
from random numbers; they are not ours to mark); the AEAD tags and the comparison of Finished
(BearSSL's; the TLS 1.2 Finished is compared with plain `memcmp`, told to BearSSL); another CPU
(the code BearSSL picks differs on arm64); a compiler other than gcc (a compiler may turn a mask
into a branch, which is why the check runs on the built binary); and the timing itself: Valgrind
sees data dependence, not time. The statistical run (dudect, hours, on GitHub Actions or Buildbot)
is the next item and is not here.

## What was and was not run

Run on 2026-12-17, Linux x86-64, Valgrind 3.22.0, Nim 2.4.0, gcc: the eight cases above, in
`-d:release` and in `-O1`, all passing; the tool made to fail by removing one entry of the list
(it named the place) and by adding an entry that no run saw (it failed on the stale entry).

Not run: the job on GitHub; Linux arm64; clang; dudect; the key kinds not in `tests/certs` (P-384,
P-521, RSA 4096 as a server key).
