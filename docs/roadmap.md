# Roadmap

Explanation: what is planned, and what was considered and not done. Nothing here is a promise of a
date, but the items under "Next" are what the maintainer intends to do in the twelve months
from 2026-12-10 (that is, in 2027); a delay is written here, and an item dropped moves to
"Considered and not done" with the reason.

## Next

- **X25519MLKEM768** (the post-quantum hybrid key exchange of TLS 1.3): the BearSSL fork has it
  since v0.6.1-tls13.3, off by default, and the pin carries it since 0.1.3; what is left is an
  option of the configuration, off by default, like the fork's, with its tests and its page in
  [api.md](api.md).
- **The key-exchange group of a connection**, asked for after the handshake, and a setting that
  allows only the hybrid groups (a server that must agree only a post-quantum group needs both: to
  refuse the rest, and to write the group in its audit line). Asked for by a server built on the
  package, 2026-12-14. Which hybrid groups the engine has beyond X25519MLKEM768 is to be checked
  first.
- **ALPN that accepts a client with none**: today a server with protocols refuses a client that
  offers no ALPN (Go's `net/http` client with its own `tls.Config` sends none). A setting is
  wanted that selects `h2` or `http/1.1` when offered and lets a client that offers neither
  connect; the default stays as it is. Asked for by the same server, 2026-12-14.
- **A client certificate that is asked for and not required**: today `requireClientCert(false)`
  means the server never asks, and `true` means it refuses a client without one. A mode is wanted
  where the server asks, verifies a certificate that is shown (and `peerCert` returns it), and lets
  a client that shows none complete the handshake (`peerCert` empty), so that one listener serves
  both kinds of clients; the program then decides what a client without a certificate may do. The
  default stays as it is. Asked for by the same server, 2026-12-14.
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
