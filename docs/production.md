# Production checklist

How-to: what to check before a program with bearssl_tls carries real traffic. Each line is a task;
the reasons are in [threat-model.md](threat-model.md).

## Version and build

- [ ] Pin a release tag or its commit in your `.nimble` (`requires "https://github.com/zystem/nim-bearssl-tls#vX.Y.Z"`), and verify the release ([verifying-releases.md](verifying-releases.md)).
- [ ] Use a supported release ([supported-versions.md](supported-versions.md)); watch the repository's releases and security advisories.
- [ ] Check which copy was built: the nimcache's `.json` names `bearssl_tls-<version>` and `bearssl-<version>`. With two copies of one version installed, Nim takes either; remove the old ones (`nimble uninstall`) or build with a clean `NIMBLE_DIR`.
- [ ] Build with `-d:release` and your hardening flags, for example `--passC:"-fstack-protector-strong -D_FORTIFY_SOURCE=2"`; they reach gtls.c and BearSSL too.

## Keys and certificates

- [ ] The private key is in a file only the program's user can read (mode 0600), unencrypted (the package reads no encrypted key), and backed up where your keys are backed up.
- [ ] After `setIdentity`, overwrite the string that held the key (the package wipes its own copies, not yours).
- [ ] The chain given to `setIdentity` is leaf first, then the intermediates.
- [ ] Clients trust only the CA that issues your server certificates (`addTrustedCa`), not a whole system bundle, unless they talk to the public web.
- [ ] A renewal plan: a new certificate means a new configuration and new connections from it (a configuration cannot change in use). Renew well before expiry; check both clocks.
- [ ] Revocation: a compromised peer certificate goes on the deny list (`denyCertificate`) of a new configuration; keep `setSessionLifetime` as short as you can accept (default 600 s).

## Policy

- [ ] Versions: the default 1.2 to 1.3, or `setVersions(tls13, tls13)` if every peer has 1.3.
- [ ] ALPN: give the protocol your program speaks on both ends, so that a peer that speaks another is refused.
- [ ] Client certificates: `requireClientCert` (or `clientCaPem`) on a server that must know who connects; authorize with the names of `parsePeerCert`. A server that must also serve clients that cannot present a certificate uses `allowNoClientCert`: those clients have no identity (`peerCert` is empty) and the program must hold them to something else (listed addresses, signed requests) before it lets them do anything.

## The program around it

- [ ] Every connection checks `checkPeer` (or handles `TlsError` from `pullApp`) before it trusts what it reads.
- [ ] A timeout for the handshake and for idle connections: the package has none.
- [ ] A limit on the number of connections: each takes about 40 KiB.
- [ ] Log `errorMessage(t)` of failed handshakes ([troubleshooting.md](troubleshooting.md)); never log keys or plaintext.

## Drills

- [ ] Replace the server certificate on a test system, and see clients reconnect.
- [ ] Deny a test client certificate, and see it refused.
- [ ] Update to a new release on a test system first; read [upgrading.md](upgrading.md).
