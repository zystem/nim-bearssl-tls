# Troubleshooting

How-to: find the message you got, read what it means and what to do. Every message the package can
raise is here; `tests/tdocs.nim` fails when the code has a message this page lacks. The calls are
described in [api.md](api.md).

## Messages of a configuration or a new connection

`TlsError` from a setter, `newClientTls` or `newServerTls`. The text is `<what>: <message>`, where
`<what>` is `CA`, `identity`, `deny list`, `client session` or `server session`.

| Message | Meaning | What to do |
|---|---|---|
| `invalid PEM in CA bundle` | The text given to `addTrustedCa` is not PEM (a broken `-----BEGIN` line, base64 that does not decode). | Check the file: `openssl x509 -in ca.pem -noout -subject`. Pass the file's content, not its name. |
| `no certificate in CA bundle` | The PEM holds no `CERTIFICATE` block. | Give the CA certificate, not a key or a CSR. |
| `CA certificate N: decode error D` | Certificate number N (from 1) of the bundle is not a certificate BearSSL can read; D is BearSSL's error code. Nothing of the bundle was added. | Remove or replace that certificate. |
| `invalid PEM in certificate chain` | The chain given to `setIdentity` is not PEM. | As above, for the chain file. |
| `no certificate in chain` | The chain holds no `CERTIFICATE` block. | Give the leaf first, then the intermediates. |
| `invalid PEM in private key` | The key is not PEM. | Check it: `openssl pkey -in key.pem -noout`. |
| `no private key in PEM` | No `PRIVATE KEY`, `RSA PRIVATE KEY` or `EC PRIVATE KEY` block. | An encrypted key (`ENCRYPTED PRIVATE KEY`) is not read: decrypt it first (`openssl pkey -in enc.pem -out key.pem`), and keep the result protected. |
| `private key decode error D` | The key block does not decode (D is BearSSL's code). | Re-export the key: `openssl pkey -in key.pem -out key2.pem`. |
| `unsupported private key` | The key decoded, but it is neither an RSA nor an EC key. | Use an RSA or ECDSA key (an Ed25519 key is not supported). |
| `out of memory` | An allocation failed. | Nothing in the configuration changed; the process is short of memory. |
| `the TlsConfig is in use (a connection, share, a server or a channel has it) and cannot change: build a new one` | A setter was called after the configuration was first used (a connection, `share`, `freeze`). | Build a new configuration for the new settings. |
| `versions: A to B is not a range of TLS 1.2 and 1.3` | `setVersions` got `tlsNone`, or `min` above `max`. | `setVersions(tls12, tls13)`, `(tls13, tls13)` or `(tls12, tls12)`. |
| `not a SHA-256 fingerprint: ...` | `denyCertificate` got something other than 64 hex digits (colons allowed). | `openssl x509 -in cert.pem -noout -fingerprint -sha256`, or `PeerIdentity.fingerprint`. |
| `client needs trust anchors` | `newClientTls` on a configuration without `addTrustedCa`. | Add the CA that signs the server's chain. |
| `server needs a certificate and key` | `newServerTls` on a configuration without `setIdentity`. | Call `setIdentity` (or use `tlsServerConfig`). |
| `more than 8 ALPN protocols` | The `alpn` list of a connection has more than 8 names. | Offer at most 8. |
| `an ALPN protocol name must be 1 to 255 bytes` | An empty name, or one longer than 255 bytes. | Fix the name (`h2`, `http/1.1`). |
| `cannot start the handshake` | BearSSL could not start the engine of the connection: for example a server name longer than 255 bytes, or no random seed from the system. | Check the server name; on a system without `getrandom` or `/dev/urandom` the engine cannot be seeded. Report it with the values if neither applies. |

## Messages of a session

From `checkPeer`, `pullApp` or `errorMessage`, once the handshake failed.

| Message | Meaning | What to do |
|---|---|---|
| `TLS: certificate not signed by a trusted CA` | The peer's chain does not lead to a trust anchor of the configuration. | Add the right CA (`addTrustedCa`), or make the peer send its intermediates. |
| `TLS: server name does not match the certificate` | The `serverName` of `newClientTls` is in no dNSName (or the CN), or the IP address in no iPAddress entry, of the server's certificate. | Connect with the name the certificate has, or reissue the certificate with the name. |
| `TLS: certificate expired or not yet valid` | A certificate of the chain is outside its validity. | Renew it; check the clocks of both ends. |
| `TLS: the client presented no certificate` | The server requires a client certificate (`requireClientCert`) and the client sent none. | Give the client an identity (`tlsClientConfig(ca, chain, key)`). |
| `TLS: the peer presented no certificate` | The peer sent an empty certificate message. | As above. |
| `the private key does not match the certificate` | `setIdentity` (or `tlsServerConfig`, `tlsClientConfig`) was given a key that is not the one of the first certificate of the chain: the key of another certificate, a key of another kind (RSA with an EC certificate), or a chain that does not start with the leaf. Before 0.3.1 this was found only in the handshake, as an alert 47. | Give the key that belongs to the certificate, and the chain leaf first. |
| `cannot check the private key against the certificate` | The first certificate cannot be read, or its key is of a kind or a curve this package does not handle (for example Ed25519). | Use an RSA or an EC (P-256, P-384, P-521) certificate. |
| `TLS: the key exchange is not the post-quantum hybrid group X25519MLKEM768 (it is ...)` | `requireHybridGroup` is on and the session agreed another group (the peer does not have the hybrid group, or the session is TLS 1.2). | Turn `enableMlkem768` on at the peer and allow TLS 1.3, or turn `requireHybridGroup` off. |
| `cannot turn on X25519MLKEM768` | The work area of the hybrid group could not be allocated, or the engine refused it (out of memory). | Free memory; each connection needs about 22 KiB while the group is on. |
| `peer did not present a trusted certificate` | The handshake ended, but the peer did not authenticate as the configuration requires. | As for the two above. |
| `TLS: the peer's certificate is on the deny list` | A certificate of the peer's chain has a fingerprint given to `denyCertificate`. | Intended: that certificate was revoked by you. |
| `TLS: certificate exceeds a limit (a client certificate of more than 128 KiB)` | A certificate (or chain) larger than the engine takes. | Use a smaller certificate. |
| `TLS: unsupported protocol version (TLS 1.2 or 1.3 is required)` | The peer has no version in the range of `setVersions` (for example a TLS 1.2-only peer and `setVersions(tls13, tls13)`). | Widen the range, or update the peer. |
| `peer did not negotiate ALPN h2 or ...` | ALPN was asked for, and the peer selected none of the protocols (or the client offered none the server accepts). | Offer the same protocol on both ends, or pass an empty `alpn` to take no part in ALPN. |
| `TLS: peer sent fatal alert N` | The peer ended the handshake with alert N: 40 handshake_failure (no common cipher or group), 42 bad_certificate, 46 certificate_unknown or 48 unknown_ca (the peer does not trust our chain), 70 protocol_version, 112 unrecognized_name, 116 certificate_required, 120 no_application_protocol. | Read the peer's log for its side of the story; fix our chain or the shared settings. |
| `TLS: sent fatal alert N` | We ended the handshake with alert N (numbers as above) because of what the peer sent. | The peer's message broke a rule; see its version and settings. |
| `TLS error N` | Another BearSSL error code N (`BR_ERR_*` in BearSSL's `bearssl_ssl.h`). | Report it with N and what the peer is ([SECURITY.md](../SECURITY.md) if it may weaken TLS). |
| `TLS session closed` | Not an error: `errorMessage` of a session that closed cleanly. | — |

## Symptoms without a message

| What you see | Cause | What to do |
|---|---|---|
| The handshake hangs; both ends wait | A buffered `std/net` socket: `recv(pointer, size)` waits for `size` bytes. Or the loop reads before it sends what the engine has. | `newSocket(buffered = false)`; send first, then read ([guides/blocking-socket.md](guides/blocking-socket.md)). |
| A client with `setVersions(tls13, tls13)` fails with `TLS: unsupported protocol version` against a server that has 1.3 | The program was built against an old nim-bearssl (0.3.1, BearSSL before 9e06e87), whose client refused this. With two copies of the same version installed, Nim takes either. | Use bearssl_tls 0.1.1 or later (nim-bearssl 0.3.1.2). Check which one was built: the nimcache's `.json` names the `bearssl-<version>` directory. |
| A TLS 1.3 client stops getting data after the handshake, with no error: `pushRecords` takes 0 bytes from then on, `pullApp` gives nothing, `isClosed` stays false. Against grpc-java (Netty). | The program was built against nim-bearssl before 0.3.1.4 (BearSSL before v0.6.1-tls13.4): the engine read only the first of two NewSessionTicket messages that the server sent in one record, and then took no more input. TLS 1.2 is not affected. | Use bearssl_tls 0.1.3 or later. Check which one was built: the nimcache's `.json` names the `bearssl-<version>` directory. |
| `AddressSanitizer:DEADLYSIGNAL` without end, now and then, at the start of `nimble asan` | The kernel's `vm.mmap_rnd_bits` is above 28, which older libasan cannot handle. | As root: `sysctl vm.mmap_rnd_bits=28`; the CI does this itself. |
| `pushApp` returns 0 | The handshake is not done, or the peer is not verified (`checkPeer` raises the reason). | Finish the handshake first. |
| `pullApp` gives nothing | No complete record has arrived yet. | Read from the socket, `pushRecords`, ask again. |
