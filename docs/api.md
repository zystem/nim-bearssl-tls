# API reference

Reference: every name the package exports, what it does, its default and when it raises. The source
of truth is the code ([src/bearssl_tls.nim](../src/bearssl_tls.nim),
[src/bearssl_tls/peerid.nim](../src/bearssl_tls/peerid.nim)); `tests/tdocs.nim` fails when an
exported name has no line here. How the parts fit: [architecture.md](architecture.md). A whole
program: [guides/blocking-socket.md](guides/blocking-socket.md).

```nim
import bearssl_tls                  # configurations, connections
import bearssl_tls/peerid           # what a server reads out of a client certificate
```

Every proc that can fail raises `TlsError`, a `CatchableError`; its message is listed in
[troubleshooting.md](troubleshooting.md). No proc of this package reads or writes a socket or a
file.

## Types

| Name | What it is |
|---|---|
| `TlsError` | The one exception of the package (`object of CatchableError`). |
| `TlsConfig` | Trust anchors, our identity and the policy, shared by many connections. A `ref`; see "Configuration" for when it may change and how threads share it. |
| `TlsConn` | One TLS session, client or server. A `ref`; driven by one thread at a time. |
| `TlsVersion` | `tlsNone` (before the handshake is done), `tls12` (0x0303), `tls13` (0x0304). |
| `KeyExchangeGroup` | The group of the key exchange: `kxNone`, `kxSecp256r1`, `kxSecp384r1`, `kxSecp521r1`, `kxX25519`, `kxX25519Mlkem768` (the post-quantum hybrid, named `X25519MLKEM768`), `kxOther`. `$` gives the IANA name. |
| `CipherOrder` | `coAuto` (default: AES-GCM first on a CPU with AES-NI and PCLMULQDQ, ChaCha20-Poly1305 first elsewhere), `coAesGcmFirst`, `coChaChaFirst`. All three offer the same suites; only the order differs. |
| `PeerIdentity` | What `parsePeerCert` read from a certificate (module `bearssl_tls/peerid`). |

## Configuration

A `TlsConfig` is built with the setters below, on one thread, and is then **in use**: the first
connection made from it, `share`, or `freeze` ends the building, and from then on every setter
raises `TlsError` ("the TlsConfig is in use ..."). To change a configuration, build a new one. A
running connection keeps the configuration it was made with alive (counted with atomic operations).

| Proc | What it does | Default when not called | Raises |
|---|---|---|---|
| `newTlsConfig(): TlsConfig` | An empty configuration. | — | out of memory |
| `tlsClientConfig(caPem, certChainPem = "", privateKeyPem = "", cipherOrder = coAuto): TlsConfig` | A client that trusts `caPem`; with a chain and key it also authenticates itself. | no client certificate | as `addTrustedCa`, `setIdentity` |
| `tlsServerConfig(certChainPem, privateKeyPem, clientCaPem = "", cipherOrder = coAuto): TlsConfig` | A server with this identity; with `clientCaPem` clients must present a certificate it signed (`requireClientCert`). | clients are not asked for a certificate | as `setIdentity`, `addTrustedCa` |
| `addTrustedCa(c, pem)` | Adds the CA certificates of `pem` (one or many) as trust anchors. All are added, or none if one is not valid. | none: a client config without one cannot make a connection ("client needs trust anchors") | the PEM or a certificate is not valid; in use |
| `setIdentity(c, certChainPem, privateKeyPem)` | Our chain (leaf first) and its key: RSA or EC, PKCS#1, SEC1 or PKCS#8, unencrypted. The key must belong to the first certificate of the chain, and a pair that does not fit is refused here ("the private key does not match the certificate"), not in the handshake. Replaces the identity the configuration had; on an error the configuration is unchanged. | none: a server config without one cannot make a connection ("server needs a certificate and key") | the PEM, the chain or the key is not valid; the key does not match the certificate; in use |
| `setCipherOrder(c, order)` | The preferred cipher. A server's order decides; a client offers in this order. | `coAuto` | in use |
| `setVersions(c, min = tls12, max = tls13)` | The TLS versions a connection may use. A client offers the highest, a server takes the highest both have. `setVersions(tls13, tls13)` refuses peers without TLS 1.3. | 1.2 to 1.3 | `tlsNone`, `min` above `max`; in use |
| `setSessionLifetime(c, seconds)` | How long a session may be resumed (TLS 1.2 session ids, TLS 1.3 tickets). 0 turns resumption off. A resumed session is not checked against the certificate again, so this is also how long a revoked certificate still works for a peer that already has a session. | `defaultSessionLifetime` = 600 seconds | in use |
| `requireClientCert(c, on = true)` | Server: refuse clients without a certificate that chains to a trust anchor of `c`. | off | in use |
| `allowNoClientCert(c, on = true)` | Server that asks for client certificates (`requireClientCert`, or `clientCaPem`): let in a client that shows none. A certificate that is shown is still checked against the trust anchors and the deny list, and a client whose certificate does not pass is refused as before. For a client without one `peerCert` is empty and `parsePeerCert` of it is not `authenticated`: TLS did not authenticate it, so the program decides what it may do. Its sessions are not resumed. Without `requireClientCert` the server asks for nothing and this does nothing. | off | in use |
| `enableMlkem768(c, on = true)` | Offer the hybrid key exchange X25519MLKEM768 (TLS 1.3, post-quantum) and prefer it: a client offers it next to X25519, a server takes it when the client lists it. A peer without it gets the groups of before. About 22 KiB of memory for each connection while it is on, wiped after the handshake. Does nothing when the configuration allows TLS 1.2 only. Does not lower a `requireHybridGroup`. | off | in use |
| `requireHybridGroup(c, on = true)` | Turns `enableMlkem768` on, and a session that did not agree X25519MLKEM768 fails: after the handshake `checkPeer` raises and no data moves (a session of the server that refuses it is final). A TLS 1.2 session has no hybrid group, so it fails too: build such a configuration with `setVersions(tls13, tls13)`. | off | in use |
| `denyCertificate(c, sha256Fingerprint)` | Refuse a peer whose chain holds the certificate with this SHA-256 fingerprint (64 hex digits, colons allowed; as `openssl x509 -fingerprint -sha256` prints it and as `PeerIdentity.fingerprint` has it). The package's answer to revocation: it reads no CRL and asks no OCSP responder. | empty list | not a fingerprint; in use |
| `freeze(c)` | Ends the building now (the setters raise from then on). | — | never |
| `share(c): TlsConfig` | Another `TlsConfig` object for the same configuration, for another thread: a Nim `ref` must not be copied between threads. Ends the building. | — | never |
| `defaultSessionLifetime` | The constant 600 (seconds). | — | — |

## Connection

| Proc | What it does | Raises |
|---|---|---|
| `newClientTls(c, serverName, alpn): TlsConn` | A client session. `serverName` must match a DNS name of the server's certificate (dNSName, or the CN), or, for an IP address, an iPAddress entry; no SNI is sent for an IP address. `alpn`: the protocols offered, at most 8 of 1 to 255 bytes; the server must select one, or the session fails. Empty: no ALPN is sent and whatever the server does is accepted. | no trust anchors, ALPN list not valid, out of memory |
| `newServerTls(c, alpn): TlsConn` | A server session. `alpn`: the protocols accepted, in order of preference; a client that offers none of them, or no ALPN, is refused. Empty: the server takes no part in ALPN. | no identity, ALPN list not valid, out of memory |
| `pushRecords(t, data): int` | Gives bytes received from the network; returns how many were taken (fewer than given when the engine's input buffer is full: give the rest after `pullApp`/`pullRecords`). | never |
| `pullRecords(t): seq[byte]` | The records ready to be sent to the network (handshake, encrypted data, alerts). Empty when there is nothing. | never |
| `pushApp(t, data): int` | Queues plaintext to send; returns how many bytes were taken: 0 during the handshake and for a peer that is not verified. Call `flush`, then `pullRecords`. | never |
| `flush(t)` | Makes the engine turn the queued plaintext into records now. | never |
| `pullApp(t, dst)` | Appends the plaintext received so far to `dst`. Nothing until the peer is verified. | the peer failed (as `checkPeer`) |
| `checkPeer(t)` | Raises if the handshake failed, ALPN is not one of ours, or the peer did not authenticate as required. Does nothing while the handshake goes on and once the peer is verified. A failure is final: asking again raises again. | the reason, see [troubleshooting.md](troubleshooting.md) |
| `handshakeDone(t): bool` | The handshake is done (application data may flow). | never |
| `isClosed(t): bool` | The session is closed (by `close`, by the peer's close_notify, or by an error). | never |
| `close(t)` | Starts a clean close: a close_notify alert is queued; send it with `pullRecords`. | never |
| `errorMessage(t): string` | Why the session failed, in words; "TLS session closed" for a clean close. | never |
| `version(t): TlsVersion` | The version in use once the handshake is done; `tlsNone` before. | never |
| `keyExchangeGroup(t): KeyExchangeGroup` | The group of the key exchange, once the handshake is done; `kxNone` before that and for a TLS 1.2 session that was resumed (it made no key exchange). A resumed TLS 1.3 session has the group of its new key exchange. | never |
| `alpn(t): string` | The ALPN protocol selected; "" without one, and before the handshake is done. | never |
| `resumed(t): bool` | After the handshake: the session was resumed, not made afresh. | never |
| `peerCert(t): seq[byte]` | Server with client certificates: the DER of the client's certificate, once the peer is verified (also on a resumed session). Empty otherwise. | never |

## Peer identity (`bearssl_tls/peerid`)

| Name | What it is |
|---|---|
| `parsePeerCert(der): PeerIdentity` | The identity in a DER certificate, usually `peerCert(t)`. A certificate this reader cannot make sense of gives an identity with `certDer` and `fingerprint` only. Never raises. |
| `PeerIdentity.authenticated` | true: the certificate came from a verified peer (`parsePeerCert` sets it, and not for an empty input: a client let in by `allowNoClientCert`; a default `PeerIdentity` has false). |
| `PeerIdentity.certDer` | The certificate, DER. |
| `PeerIdentity.subject` | The subject's commonName; "" if it has none or it is not text. |
| `PeerIdentity.dnsNames` | The subjectAltName dNSName entries. |
| `PeerIdentity.uris` | The subjectAltName URI entries (a SPIFFE ID is one). |
| `PeerIdentity.emails` | The subjectAltName rfc822Name entries. |
| `PeerIdentity.ipAddresses` | The subjectAltName iPAddress entries, as text. |
| `PeerIdentity.fingerprint` | SHA-256 of `certDer`, 64 lowercase hex digits; the form `denyCertificate` takes. |

At most 1000 names of each kind are kept.

## Threads

- A `TlsConfig` is filled by one thread, then shared read-only. Each thread that needs it takes its
  own object with `share` and never copies another thread's `TlsConfig` reference.
- A `TlsConn` is used by one thread at a time; a program that drives one connection from several
  threads holds a lock around every call.
- Nothing in the package blocks, sleeps or starts a thread.

## Compile-time switches

None the user needs. `-d:gtlsProbe` exists for `tests/tcryptoimpl.nim` and `tests/tmultimsg.nim`
only. It adds `implementationOf`, which says which BearSSL implementation of a primitive a
connection uses, and `ticketRecord`, which makes a record of NewSessionTicket messages with the
sending keys of a TLS 1.3 server connection. Do not use them in a program.
