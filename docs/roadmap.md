# Roadmap

Explanation: what is planned, and what was considered and not done. Nothing here is a promise of a
date, but the items under "Next" are what the maintainer intends to do in the twelve months
from 2026-12-10 (that is, in 2027); a delay is written here, and an item dropped moves to
"Considered and not done" with the reason.

## Next

- **The other hybrid groups** (SecP256r1MLKEM768, SecP384r1MLKEM1024): the engine has only
  X25519MLKEM768 (turned on by `enableMlkem768` since 0.2.0); a program that must agree "one of
  three" groups can require only the one there is. Waits for the engine.
- **The cryptography checks**: TIMECOP has been in CI since 0.3.12 ([timecop.md](timecop.md)), the
  Wycheproof vectors of key shares since 0.3.13 and 0.3.14 ([wycheproof.md](wycheproof.md)), the
  dudect run since 0.3.16 ([dudect.md](dudect.md), the first long run not yet made). tlsfuzzer against a server since 0.3.18 ([tlsfuzzer.md](tlsfuzzer.md)). Next: P-384 in dudect (RSA 2048 since 0.3.17).
- **Fuzz targets for the handshake**: tickets and session data from the peer (resumption, after the
  next BearSSL release). `parsePeerCert` has its target since 0.3.8, the server fed with a client's
  records since 0.3.9 and the client fed with a server's records since 0.3.10 ([fuzzing.md](fuzzing.md)).

## Considered and not done

- **ALPN that accepts a client with none**: a server with protocols refuses a client that offers
  none, on purpose. Requiring ALPN is the defence against ALPACA (cross-protocol attacks, where a
  connection meant for one protocol is steered to a server of another that shares the certificate);
  a mode that lets such a client in would remove it. A server that serves `h2` and `http/1.1`
  already gets both from the order of its list; a client that offers neither is not served.
  Asked for once (2026-12-14) and dropped the same day.
- **CRL and OCSP**: revocation is the deny list and short session lifetimes; fetching lists over
  the network would make the package do I/O, which it does not.
- **TLS 1.1 and older**: unsafe and not needed by the programs that use the package.
- **Encrypted private keys**: the program decrypts the key itself and passes the result.
- **Windows**: gtls.c uses POSIX threads; no program that uses the package runs on Windows.
- **Required review by a second person** before a merge: the project has one active author; see
  [GOVERNANCE.md](../GOVERNANCE.md).
