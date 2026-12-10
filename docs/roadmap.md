# Roadmap

Explanation: what is planned, and what was considered and not done. Nothing here is a promise of a
date, but the four items under "Next" are what the maintainer intends to do in the twelve months
from 2026-12-10 (that is, in 2027); a delay is written here, and an item dropped moves to
"Considered and not done" with the reason.

## Next

- **X25519MLKEM768** (the post-quantum hybrid key exchange of TLS 1.3): the BearSSL fork has it
  since v0.6.1-tls13.3, off by default, and the pin carries it since 0.1.3; what is left is an
  option of the configuration, off by default, like the fork's, with its tests and its page in
  [api.md](api.md).
- **CI on arm64**, where BearSSL picks other implementations of the primitives.
- **A fuzz target** for `parsePeerCert` and for the handshake fed with random records.
- **An example with chronos**, run by a test like the blocking one.

## Considered and not done

- **CRL and OCSP**: revocation is the deny list and short session lifetimes; fetching lists over
  the network would make the package do I/O, which it does not.
- **TLS 1.1 and older**: unsafe and not needed by the programs that use the package.
- **Encrypted private keys**: the program decrypts the key itself and passes the result.
- **Windows**: gtls.c uses POSIX threads; no program that uses the package runs on Windows.
- **Required review by a second person** before a merge: the project has one active author; see
  [GOVERNANCE.md](../GOVERNANCE.md).
