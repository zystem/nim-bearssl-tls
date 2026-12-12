# FAQ

Explanation: short, direct answers. Details are linked.

**Is it a TLS library I can drop in instead of `std/net`'s SSL?**
No. It does no I/O: your program moves the bytes between a `TlsConn` and its socket. That is one
loop ([guides/blocking-socket.md](guides/blocking-socket.md)), and it lets the same code run with
threads, chronos or in memory.

**Why not OpenSSL?**
For a small or static program, for TLS 1.3 without a system library, and for the same TLS on every
machine. If your program already links OpenSSL and you are happy with it, use it.

**Does it do TLS 1.3?**
Yes, and 1.2. The default range is 1.2 to 1.3 and 1.3 is used when both ends have it;
`setVersions(tls13, tls13)` refuses peers without 1.3. TLS 1.1 and older are not supported.

**Does it check the server's name?**
Yes. `newClientTls(cfg, "name", alpn)` checks the name against the DNS names (or the CN) of the
certificate; an IP address is checked against the iPAddress entries.

**Can a server require client certificates (mutual TLS)?**
Yes: `tlsServerConfig(chain, key, clientCaPem)` or `requireClientCert`. The server reads the
client's names with `parsePeerCert(peerCert(t))` ([api.md](api.md)).

**How do I revoke a certificate?**
Put its SHA-256 fingerprint on the deny list (`denyCertificate`) of a new configuration, and keep
the session lifetime short: a resumed session is not checked again. There is no CRL or OCSP.

**Which ciphers?**
TLS 1.3: AES-128-GCM, AES-256-GCM, ChaCha20-Poly1305. TLS 1.2: ECDHE with the same three, ECDSA or
RSA certificates. AES-GCM comes first where the CPU has AES-NI, ChaCha20 elsewhere
(`setCipherOrder`).

**Is it safe to use from many threads?**
A configuration, once built, is shared read-only (each thread takes `share(cfg)`). A connection is
used by one thread at a time ([api.md](api.md), "Threads").

**How much memory does a connection take?**
About 33 KiB of buffer plus the BearSSL contexts, some 40 KiB for a client; measured in nimgrpc:
about 37 KiB per end after the handshake.

**Which platforms?**
Linux x86-64 and arm64 are built and tested in CI ([supported-versions.md](supported-versions.md)). Other
POSIX systems are likely to work and are not tested.

**Which Nim?**
2.2.12 or later; CI runs 2.2.12 and 2.4.0.

**Why a fork of BearSSL?**
Upstream BearSSL has no TLS 1.3. The fork [zystem/BearSSL](https://github.com/zystem/BearSSL) adds
it, with its own tests (tlsfuzzer, interoperability) and releases.

**Is it audited?**
Not by anyone outside the project. What is checked and how: [assurance-case.md](assurance-case.md).

**I found a security problem.**
Report it privately: [SECURITY.md](../SECURITY.md).
