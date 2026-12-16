# Wycheproof vectors at the level of TLS

How-to: run the Wycheproof vectors of key exchanges (X25519 and ECDH on P-256, P-384, P-521) against a
server session, and read the result.
Which vectors run and what each decision is are at the end.

[Wycheproof](https://github.com/C2SP/wycheproof) is a set of test vectors with known weak spots of
cryptographic code (low-order points, twists, non-canonical encodings, edge cases of the
multiplication). This package has no primitive of its own to test: the key exchange is BearSSL's,
and its vectors are run on the wrapper in the `nim-bearssl` package. What is ours is what the TLS
layer does with a key share that the peer sends, so the vectors are put into the key_share of a real
TLS 1.3 ClientHello and a server session reads it.

## Run it

```sh
nim c -r --hints:off tests/twycheproof.nim
```

It prints (after the compiler's lines):

```text
[Suite] Wycheproof at the level of TLS: the key share of a ClientHello
  [OK] control: the unchanged ClientHello gets a ServerHello; a share of zeros gets the alert 47
  x25519_test.json: 518 ran, 487 accepted, 31 refused as expected, 0 skipped, 0 deviations
  [OK] X25519 (x25519_test.json)
  ecdh_secp256r1_ecpoint_test.json: 355 ran, 330 accepted, 25 refused as expected, 0 skipped, 0 deviations
  [OK] ECDH P-256 (ecdh_secp256r1_ecpoint_test.json)
  ... (P-384: 790 ran, 19 refused; P-521: 661 ran, 29 refused)
```

`nimble test` runs it, with the other programs, and `tools/check_junit.py` reads its JUnit XML
(`build/junit/<tag>/twycheproof.xml`).

## What is checked

The vector files are in `tests/wycheproof/`, pinned by the commit in `LOCK` (the same one that
`nim-bearssl` uses); the test refuses a file whose SHA-256 is not the one in `LOCK`. The X25519 file
is the one of `nim-bearssl`; the three ECDH files (`..._ecpoint_test.json`, the public value as an
uncompressed point) were fetched from `raw.githubusercontent.com` at that commit on 2026-12-17.

For each vector the public value goes into the key_share of the ClientHello (the lengths of the
extension, the list, the message and the record follow), and the answer of a TLS 1.3 server is read:

| The vector | The server must |
|---|---|
| X25519: a shared secret that is not all zeros (every `valid` vector, and every `acceptable` one that does not give zeros: twists, non-canonical encodings, edge cases of the multiplication) | take the share: the answer is a ServerHello |
| X25519: all zeros (low-order points; the flags `LowOrderPublic` and `ZeroSharedSecret`) | refuse: the alert 47 (`illegal_parameter`), nothing else |
| ECDH, `valid` (edge cases of the doubling and of the shared secret, addition chains, CVE-2017-8932 and CVE-2017-10176) | take the share |
| ECDH, `invalid` (a point not on the curve: `InvalidCurveAttack`; a point of another curve: `WrongCurve`; a wrong encoding) | refuse: the alert 47 |
| ECDH, `acceptable`: a compressed point (`CompressedPublic`) | refuse: the alert 47, because TLS 1.3 allows only uncompressed points in a key share (RFC 8446, 4.2.8.2) |

The decision for the second row is the one of RFC 8446 (abort the handshake); RFC 7748 lets an
implementation take such a point, and BearSSL's multiplication would return the zeros, so it is the
check of the fork's engine that makes the refusal. The test decides by the `shared` of the vector,
not by its flags alone. A flag that the test does not know fails the run: the decision for it is
made, written here, and added.

The control test keeps the method honest: the unchanged ClientHello must get a ServerHello, a share
of 32 zero bytes the alert 47, and a share of three bytes anything but a ServerHello.

## What was and was not run

Run on 2026-12-17, Linux x86-64, Nim 2.4.0: the 518 vectors of `x25519_test.json` (487 taken, 31
refused with the alert 47), the 355 of P-256 (330 taken, 25 refused), the 790 of P-384 (771 taken,
19 refused) and the 661 of P-521 (632 taken, 29 refused); no deviation. The test made to fail by
expecting that nothing is refused (it failed on the 31 and the 25 vectors, naming them), and by
expecting that no ECDH point is refused.

Not run: ECDSA and RSA signatures of the chain of a certificate; ML-KEM; the DER-encoded public key
files of ECDH (`ecdh_secp*r1_test.json`; the point files give the same points); that the shared
secret is the right one (the API does not show it; the key schedule is covered by the
interoperability runs of the BearSSL fork); a TLS 1.2 server (its ECDHE share is a different message);
the job on GitHub; Linux arm64. The vectors of the primitives themselves (AES-GCM, ChaCha20-Poly1305,
HMAC, HKDF, ECDSA, X25519) run in `nim-bearssl`.
