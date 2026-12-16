# Wycheproof vectors at the level of TLS

How-to: run the Wycheproof vectors of key exchanges against a server session, and read the result.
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
  x25519: 518 ran, 487 accepted, 31 refused as expected, 0 skipped, 0 deviations
  [OK] X25519 (x25519_test.json)
```

`nimble test` runs it, with the other programs, and `tools/check_junit.py` reads its JUnit XML
(`build/junit/<tag>/twycheproof.xml`).

## What is checked

The vector files are in `tests/wycheproof/`, pinned by the commit in `LOCK` (the same one that
`nim-bearssl` uses); the test refuses a file whose SHA-256 is not the one in `LOCK`.

For each vector the public value goes into the key_share of the ClientHello (the lengths of the
extension, the list, the message and the record follow), and the answer of a TLS 1.3 server is read:

| The shared secret of the vector | The server must |
|---|---|
| not all zeros (every `valid` vector, and every `acceptable` one that does not give zeros: twists, non-canonical encodings, edge cases of the multiplication) | take the share: the answer is a ServerHello |
| all zeros (low-order points; the flags `LowOrderPublic` and `ZeroSharedSecret`) | refuse: the alert 47 (`illegal_parameter`), nothing else |

The decision for the second row is the one of RFC 8446 (abort the handshake); RFC 7748 lets an
implementation take such a point, and BearSSL's multiplication would return the zeros, so it is the
check of the fork's engine that makes the refusal. The test decides by the `shared` of the vector,
not by its flags alone. A flag that the test does not know fails the run: the decision for it is
made, written here, and added.

The control test keeps the method honest: the unchanged ClientHello must get a ServerHello, a share
of 32 zero bytes the alert 47, and a share of three bytes anything but a ServerHello.

## What was and was not run

Run on 2026-12-17, Linux x86-64, Nim 2.4.0: the 518 vectors of `x25519_test.json` (487 taken, 31
refused with the alert 47, no deviation); the test made to fail by expecting that nothing is refused
(it failed on the 31 vectors, naming them).

Not run: the vectors of ECDH on P-256, P-384 and P-521 (invalid points, twists and wrong curves; the
files are not in the repository yet); ECDSA and RSA signatures of the chain of a certificate; ML-KEM;
that the shared secret is the right one (the API does not show it; the key schedule is covered by
the interoperability runs of the BearSSL fork); a TLS 1.2 server. The vectors of the primitives
themselves (AES-GCM, ChaCha20-Poly1305, HMAC, HKDF, ECDSA, X25519) run in `nim-bearssl`.
