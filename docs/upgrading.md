# Upgrading

How-to: move a program from one version of bearssl_tls to the next. What changed in each version is
in [CHANGELOG.md](../CHANGELOG.md); this page lists only what a program may have to do.

## From nimgrpc's own TLS layer (before bearssl_tls)

- `import nimgrpc/tls/tls` becomes `import bearssl_tls`, and `nimgrpc/tls/peerid` becomes
  `bearssl_tls/peerid`.
- ALPN is given to each connection: `newClientTls(cfg, name, ["h2"])`, `newServerTls(cfg, ["h2"])`.
  In nimgrpc it was always `h2`.

## To 0.1.1, 0.1.2 or 0.1.3 from 0.1.0

- Nothing in the API changed.
- Pin the new commit or tag, and check that the new copy is the one built: with two copies of
  version 0.1.0 installed, Nim takes either ([troubleshooting.md](troubleshooting.md)).
- 0.1.1 needs nim-bearssl 0.3.1.2: a client with `setVersions(tls13, tls13)` connects only with it.
- 0.1.3 needs nim-bearssl 0.3.1.4: with an older one a TLS 1.3 client stops reading after a server
  that sends two NewSessionTicket messages in one record (grpc-java does).
