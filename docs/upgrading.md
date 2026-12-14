# Upgrading

How-to: move a program from one version of bearssl_tls to the next. What changed in each version is
in [CHANGELOG.md](../CHANGELOG.md); this page lists only what a program may have to do.

## From nimgrpc's own TLS layer (before bearssl_tls)

- `import nimgrpc/tls/tls` becomes `import bearssl_tls`, and `nimgrpc/tls/peerid` becomes
  `bearssl_tls/peerid`.
- ALPN is given to each connection: `newClientTls(cfg, name, ["h2"])`, `newServerTls(cfg, ["h2"])`.
  In nimgrpc it was always `h2`.

## To 0.3.4 from 0.1.3

New API, all of it optional; a program that does not call it works as before, except for the two
changes below. Every name is in [api.md](api.md).

- **A server can ask for a client certificate and not require one**: `allowNoClientCert(c)` (0.3.0).
  A client that shows none gets in and `peerCert` is empty; one that shows a bad certificate is
  still refused.
- **The key-exchange group can be read and required**: `keyExchangeGroup(t)`, `enableMlkem768(c)`,
  `requireHybridGroup(c)` (0.2.0). The hybrid group X25519MLKEM768 is off unless you turn it on, and
  needs about 22 KiB for each connection while it is on.
- **A key of another certificate is refused when the identity is set** (0.3.1). `setIdentity`,
  `tlsServerConfig` and `tlsClientConfig` used to take any key with any chain and fail in the
  first handshake with an alert 47; they now raise `TlsError` at once ("the private key does not
  match the certificate"). A program that built such a pair and never used it gets the error now.
  The key must belong to the first certificate of the chain.
- **`parsePeerCert` of an empty input is not `authenticated`** (0.3.0). Nothing reached it before.
- There is an example with chronos ([guides/chronos.md](guides/chronos.md)); chronos is not a
  dependency of the package.

## To 0.1.1, 0.1.2 or 0.1.3 from 0.1.0

- Nothing in the API changed.
- Pin the new commit or tag, and check that the new copy is the one built: with two copies of
  version 0.1.0 installed, Nim takes either ([troubleshooting.md](troubleshooting.md)).
- 0.1.1 needs nim-bearssl 0.3.1.2: a client with `setVersions(tls13, tls13)` connects only with it.
- 0.1.3 needs nim-bearssl 0.3.1.4: with an older one a TLS 1.3 client stops reading after a server
  that sends two NewSessionTicket messages in one record (grpc-java does).
