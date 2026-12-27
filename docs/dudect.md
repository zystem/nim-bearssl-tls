# Statistical timing check of the signature (dudect)

How-to: run the dudect check and read its result. What it measures, what it does not, and what was
and was not run are at the end.

[dudect](https://github.com/oreparaz/dudect) (Reparaz, Balasch, Verbauwhede, 2016) measures the
time of an operation for two classes of input, in random order, and runs a Welch t-test on the two
sets. A large |t| says the time depends on which class the input is in. [timecop.md](timecop.md)
asks Valgrind whether a branch or an address depends on the key; dudect asks the clock whether the
time does, which also catches what the compiler or the CPU did to the code.

## What is measured

The secret is the private key of a server: EC P-256 or RSA 2048. Class 0: one key (`alice`, or
`rsaserver`), in four configurations of it. Class 1: four other keys of the same kind and size, one
configuration each (`tests/certs/rsa2048/` holds four RSA keys made for this). Each key signs with a self-signed certificate of `tests/certs/dudect/`, all of one length in a group. Each measurement makes a
server session, replays one fixed ClientHello, and reads the time of the call of the signing
function that `gtls.c` makes in the handshake (`gtls.c` built with `-DGTLS_DUDECT` takes the time
around that call; a normal build has no trace of it). TLS 1.3 and TLS 1.2 for each kind of key make four scenarios.

Two things were learned on the way and are kept, because they decide whether a number means
anything:

- Timing the whole flight of the server (from the ClientHello to the records sent back) gave
  |t| of 80 (TLS 1.3) and 20 (TLS 1.2) after ten minutes. The certificates of the five test keys
  have different lengths (619 to 851 bytes), and the hashing and the encryption of the flight
  depend on it. Timing the signing call alone removed most of it, not all: the first long run on
  GitHub (2026-12-20, one hour each) gave |t| 62 (TLS 1.3) and 12 (TLS 1.2) for P-256 and passed RSA.
  It was the certificate again, not the key: on 2026-12-24 one key with a certificate of 554 bytes
  against the same key with one of 899 bytes gave |t| 18.9 (300 s), and two keys with certificates of one
  length gave |t| 1.5 and 0.7. So both classes now sign with certificates of one length
  (`tests/certs/dudect/`, made by `tools/make_dudect_certs.py`), and the test stops when they differ. Why the
  length of the certificate reaches the time of the signing call was not looked for.
- Both classes must read and write the same places in memory, by the same instructions. A
  "constant-time" compare whose two classes were in two different arrays gave |t| of 75 with 40
  million measurements; made in one place by an index, 1.75 with 63 million.

## Run it

```sh
nim c -d:release -o:build/dudect/dudect tests/dudect.nim
build/dudect/dudect --seconds:420 --selftest-seconds:10
```

That is a short run: it shows the harness works, and its numbers say little. The real run takes
hours, is not made on a laptop, and is the workflow `dudect.yml` (GitHub Actions): every Sunday at
04:17 UTC and by hand (`workflow_dispatch`, the input `seconds` is the time of each of the four signing
scenarios, 3600 s by default, four hours in all). It prints, for each scenario, the number of measurements, the largest
|t| over the uncut set and the 100 sets cut at percentiles (as dudect does, because the long tail of
a noisy machine hides a small difference), and the seconds it really ran; the result is the JUnit
XML `build/junit/dudect/dudect.xml` (artifact `dudect`, read by `tools/check_junit.py`).

```text
dudect selftest-leaky-compare: ok (ran 10.0 s, 2429792 measurements, max |t| 7820.29)
dudect selftest-constant-time-compare: ok (ran 10.0 s, 6735423 measurements, max |t| 1.17)
dudect sign-ec-p256-tls13: ok (ran 420.0 s, 1031108 measurements, max |t| 4.42)
dudect sign-ec-p256-tls12: ok (ran 420.0 s, 907750 measurements, max |t| 3.72)
dudect: ran 860.0 s in all
```

(The numbers of the run of 2026-12-17 on a laptop.) |t| above 10 is a failure (dudect calls it
"definitely leaking"); between 4.5 and 10 it is told as suspicious and is not a failure of that run.
The thresholds are the method's and were fixed before the first run; they are not to be raised to make
a run pass. The two self-tests keep the tool honest: a compare that stops at the first difference must
give |t| above 10, and a constant-time compare must not.

## When it fails

Run it again, and longer, before believing it: a shared runner has noise and a difference of a
nanosecond can reach |t| 10 with tens of millions of measurements. A |t| that keeps growing with the
number of measurements, in the same set, in two runs, is a difference in the code. Then read the
signing path with [timecop.md](timecop.md) for the branch or the address that depends on the key. If it
is in BearSSL, it is BearSSL's to fix and is told to its session; never lower the check.

## What it covers and what it does not

Covers: the time of the signing call, TLS 1.3 and TLS 1.2, ECDSA P-256 with five keys of
`tests/certs` and RSA 2048 with five keys (RSA-PSS in TLS 1.3, PKCS#1 v1.5 in TLS 1.2), on the CPU
of the runner.

Does not cover: RSA of other sizes (a key of another size takes another time, so two classes must be
of one size); P-384 and P-521; the client's key in mutual TLS; the ephemeral keys and the record keys; the
comparison of Finished and the AEAD tags (BearSSL's); another CPU. Five keys are few: a leak that
depends on a property that none of them has (a very small private scalar, say) is not seen.

## What was and was not run

Run on 2026-12-17, laptop, Linux x86-64, Nim 2.4.0, `-d:release`, gcc: the self-tests (leaky compare:
|t| 7 820 to 102 858 in 10 to 30 s; constant-time compare: 1.17 to 1.75); the signing scenarios for
420 s each (1.03 million and 0.91 million measurements): |t| 4.42 (TLS 1.3) and 3.72 (TLS 1.2). The
|t| of TLS 1.3 grew with the number of measurements (2.1 at 375 000, 3.4 at 745 000, 4.4 at 1.03 million),
so this short run does not say the time is independent of the key, and does not say it is not.

Run on 2026-12-24, laptop (a run under half an hour), after the change to certificates of one length: the
self-tests (leaky compare |t| 16 957; constant-time compare 1.79) and the four signing scenarios for 300 s each: |t| 1.55 and 1.89
(P-256, TLS 1.3 and 1.2), 1.55 and 0.85 (RSA 2048). Before it, the same kind of run with certificates of two lengths gave |t| 18.

Run on GitHub Actions, with the new certificates (2026-12-26 by hand, 2026-12-27 by schedule; one run of 4 hours each,
the four scenarios of 3600 s): signing |t| 1.75, 1.43, 2.00, 2.73 and then 8.33, 7.61, 2.37, 2.32 (P-256 TLS 1.3 and 1.2, RSA 2048 TLS 1.3 and 1.2): all
below 10, the P-256 ones of the second run above the 4.5 that is marked suspicious. **Both runs failed** on the self-test of the constant-time
compare: |t| 122.77 and 157.37 (2.14 on 2026-12-20, 1.0 to 2.3 in four local runs of 20 s, two with Nim from the mirror image). The cause is not
found. A CPU that differs from run to run is the suspect (the step "The runner" of `dudect.yml` now prints it, from 0.3.34 on); the
threshold, the time and the scenario are not changed.

Not run: the cause of that self-test result; another CPU; P-384, P-521, RSA 3072 and 4096. The long run is the
result that counts.
