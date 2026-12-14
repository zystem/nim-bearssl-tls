# Threat model

Explanation: what bearssl_tls protects, from whom, where it can be attacked, and what it leaves to
the program that uses it. How it is built: [architecture.md](architecture.md). The measures and the
evidence for them: [assurance-case.md](assurance-case.md).

## What it protects

- **Confidentiality and integrity** of the application data on a connection between two ends that
  use the package (or one end and any TLS 1.2/1.3 peer).
- **Authentication of the server** to a client (always: a client without trust anchors cannot make
  a connection), and of the client to a server when the server requires client certificates.
- **The secrets it holds**: the private key of the identity, the master secrets of sessions, the
  record keys and the plaintext in its buffers. They live in C memory and are wiped when no longer
  needed.

## From whom

| Attacker | Can | Is stopped by |
|---|---|---|
| On the network (passive) | read every byte | encryption (ECDHE only, so earlier sessions stay secret if a key leaks later: forward secrecy) |
| On the network (active) | change, drop, replay, inject bytes; pose as the server or the client | authenticated encryption (AES-GCM, ChaCha20-Poly1305); the X.509 check of the chain, the server name and, for client certificates, the trust anchors; downgrade protection of TLS 1.3 |
| A malicious peer | send any handshake or record, valid or not, large or small | BearSSL's parser of records and messages (bounded buffers, no dynamic allocation in the engine); limits of the package (8 ALPN names, 128 KiB of certificate); a failed peer can never move data |
| A peer with a revoked certificate | connect with a certificate that is still valid by date | `denyCertificate` (fingerprint list) and the session lifetime (`setSessionLifetime`): a resumed session is not checked again |
| Another thread of the same program | race on a configuration | the configuration is frozen before use and then only read; reference counts are atomic |

## Attack surface

- **The bytes a peer sends**, through `pushRecords`: the TLS record layer and handshake of BearSSL,
  the X.509 decoder, and the ALPN, version and certificate checks of gtls.c.
- **The PEM given to the configuration** (`addTrustedCa`, `setIdentity`): trusted input from the
  program, but decoded by gtls.c and BearSSL; a broken file is refused with a message.
- **The DER of a client certificate** read by `parsePeerCert` (after the peer is verified, so it
  chains to a trusted CA).
- **A client without a certificate**, on a server with `allowNoClientCert`: anybody can connect
  without one, and TLS says nothing about who it is. A client that shows a certificate that does
  not chain to a trusted CA (or is on the deny list) is still refused: the engine alone would let
  it in, so `checkPeer` is what refuses it and no data moves before that.
- **The program's own calls**: a misuse (a setter after use, an ALPN name of 300 bytes) raises
  `TlsError`; nothing of the package reads files, sockets or the environment.

## What it does not do (the program's part)

- Keep the private key in a file only the program can read, and the PEM it read out of memory when
  the configuration is built (`newTlsConfig` says so: the package wipes its copies, not yours).
- Time out a peer that sends nothing (the package has no clock of its own for that).
- Check revocation by CRL or OCSP.
- Decide what a client certificate allows: `PeerIdentity` gives the names; authorization is the
  program's.
- Protect against an attacker who can read the process's memory or run code in it.
- Hide the length and timing of application data (TLS pads nothing by default).

## Trust in what it is built on

- BearSSL (the fork) for the primitives and the protocol. Its constant-time implementations are
  the ones a connection uses (`tests/tcryptoimpl.nim` checks which implementation each primitive
  gets on the machine of the test).
- The Nim compiler and standard library, and the C compiler.
- The fork's TLS 1.3 code is newer than upstream BearSSL's TLS 1.2 code and has been less looked
  at; the fork runs tlsfuzzer and interoperability tests against other implementations
  ([zystem/BearSSL](https://github.com/zystem/BearSSL)).
