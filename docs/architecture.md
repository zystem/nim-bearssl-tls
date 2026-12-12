# Architecture

Explanation: the parts of bearssl_tls, how a connection goes through them, and why it is built this
way. The calls themselves are in [api.md](api.md).

## The parts

```
your program
  │  socket bytes ──► pushRecords ─┐               ┌─► BearSSL engine (zystem/BearSSL fork, TLS 1.3 and 1.2)
  │  socket bytes ◄── pullRecords ─┤  TlsConn ─────┤     records, handshake, ciphers
  │  plaintext ────► pushApp ──────┤  (Nim, src/   │
  │  plaintext ◄──── pullApp ──────┘  bearssl_tls  └─► gtls.c (src/bearssl_tls/gtls.c)
  │                                   .nim)               policy: ALPN, versions, client
  │                                                       certificates, deny list, session cache,
  │  TlsConfig ── trust anchors, our identity,            wiping of secrets
  │               versions, lifetime, deny list
  │
  └─ bearssl_tls/peerid ── reads names out of a client certificate (DER)
```

| Part | Language | Does |
|---|---|---|
| `src/bearssl_tls.nim` | Nim | The API: `TlsConfig`, `TlsConn`, the state of the peer (pending, verified, failed), the error messages. Holds no secret itself. |
| `src/bearssl_tls/gtls.c` | C (C99 with POSIX) | Everything that touches BearSSL: the PEM and key decoding, the trust anchors, the X.509 checks (with the server name and IP-address check), the server policy for TLS 1.3, the session cache, the deny list, the four buffers of a connection, and the wiping of keys and plaintext. |
| `src/bearssl_tls/peerid.nim` | Nim | A small DER reader for the names of a client certificate (subject CN, DNS, URI, e-mail, IP) and its SHA-256 fingerprint. |
| nim-bearssl (fork [zystem/nim-bearssl](https://github.com/zystem/nim-bearssl)) | Nim | Compiles BearSSL's C sources into the program; its own Nim bindings are not used by gtls.c. |
| BearSSL (fork [zystem/BearSSL](https://github.com/zystem/BearSSL)) | C | The TLS engine and the primitives. The fork adds TLS 1.3. |

## A connection, step by step

1. The program builds a `TlsConfig` (trust anchors, identity). The first connection made from it
   freezes it: from then on it is read by any number of threads and changed by none.
2. `newClientTls`/`newServerTls` makes a `gtls_conn`: a BearSSL engine with a bidirectional buffer
   of 33 178 bytes, an X.509 checker on the anchors of the configuration, and the ALPN list.
3. The program moves bytes: records from the socket into `pushRecords`, records from
   `pullRecords` to the socket. BearSSL runs the handshake inside these calls.
4. When the handshake ends, the Nim side settles the peer once: ALPN is one of ours, the peer
   authenticated as required, no certificate of its chain is on the deny list. Only a verified peer
   gets plaintext through `pushApp` and `pullApp`; a failed one raises `TlsError` with the reason,
   for ever.
5. A clean close is `close` plus the close_notify that `pullRecords` gives. Freeing a `TlsConn`
   wipes its buffers (record keys and plaintext).

## Why it is built this way

- **No I/O.** The same code works with threads and blocking sockets, with chronos, with
  asyncdispatch, and in memory (the tests run whole handshakes without a socket). The program keeps
  control of timeouts, back-pressure and the event loop.
- **BearSSL**: small (the fork with TLS 1.3 adds 32 KiB to a stripped program over upstream
  BearSSL, measured in nimgrpc on 2026-11-28), no dynamic allocation in the engine, constant-time code for the secrets, and C99 that
  builds anywhere a C compiler does. The fork adds TLS 1.3, which upstream BearSSL does not have.
- **The policy in C, the API in Nim.** What must be wiped (keys, master secrets, plaintext) lives
  in C memory that `secure_zero` clears through a volatile pointer, so the optimizer cannot drop
  it; Nim's garbage-collected strings would leave copies.
- **A frozen configuration.** A connection points into the arrays of its configuration; changing
  them under it would leave it with freed memory. A configuration is therefore built once and then
  only read, and its reference count is atomic so that connections on many threads share it.
- **A failed peer stays failed.** A program that ignores an exception from `checkPeer` still sends
  and receives nothing: the check is in `pushApp` and `pullApp` as well.

## Limits

- One TLS session per `TlsConn`; no renegotiation (BearSSL refuses it for TLS 1.2; TLS 1.3 has none).
- No CRL or OCSP: revocation is the deny list (`denyCertificate`) and short session lifetimes.
- Client certificates and chains up to 128 KiB.
- Linux is the platform that is built and tested (x86-64 and arm64 in CI). The C uses POSIX threads and
  `clock_gettime`.
