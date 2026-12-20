# bearssl_tls

[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/17956/badge)](https://www.bestpractices.dev/projects/17956)

TLS 1.3 and 1.2 for Nim, client and server, on BearSSL, without I/O: your program moves the bytes
between a connection object and its socket, so the same code works with threads and blocking
sockets, with an event loop (chronos, asyncdispatch), or with no socket at all.

**Use it** when you want TLS in a small or static binary without OpenSSL, need TLS 1.3, and can
drive a socket yourself (or already have a transport that does). It checks the peer's certificate
chain and name (DNS names, and IP addresses in the iPAddress entries), offers or requires ALPN
protocols of your choice, and can require client certificates.

**Do not use it** when you need: a ready HTTPS client (this is the layer under one); revocation
by CRL or OCSP (there is a deny list of certificate fingerprints instead); TLS 1.1 or older; a
platform other than Linux (only Linux x86-64 and arm64 have been run); a stable API (the version is 0.x).

It is the TLS layer of [nimgrpc](https://github.com/zystem/nimgrpc), taken out of it so that
other programs share it. BearSSL comes from the fork
[zystem/nim-bearssl](https://github.com/zystem/nim-bearssl) of nim-bearssl, whose C sources are
the fork [zystem/BearSSL](https://github.com/zystem/BearSSL) that has TLS 1.3.

## The parts

```
your program ── socket bytes ──► TlsConn.pushRecords ─┐
             ◄─ socket bytes ─── TlsConn.pullRecords ─┤  gtls.c ── BearSSL engine (zystem/BearSSL)
             ── plaintext ─────► TlsConn.pushApp  ────┤     │
             ◄─ plaintext ────── TlsConn.pullApp  ────┘     └── TlsConfig: CAs, our key, versions,
                                                                 deny list, sessions to resume
```

A `TlsConfig` is built once (trust anchors, identity, versions) and shared by many connections and
threads; a `TlsConn` is one session, driven by one thread at a time.

## Try it

Nothing to prepare but Nim 2.2.12 or later and a C compiler; the test certificates are in the
repository. The example makes a client and a server in one process and hands the records of each
to the other ([examples/inmemory.nim](examples/inmemory.nim)):

```sh
git clone https://github.com/zystem/nim-bearssl-tls && cd nim-bearssl-tls
nimble install -d -y
nim c -r --hints:off examples/inmemory.nim
```

The last command prints (after the compiler's own lines):

```text
version: tls13, ALPN: http/1.1
the server read 18 bytes: "GET / HTTP/1.1\x0D\x0A\x0D\x0A"
```

`tests/texample.nim` runs the example and compares its output with this block.

Next: the same over real sockets, client and server
([docs/guides/blocking-socket.md](docs/guides/blocking-socket.md)); every name of the API
([docs/api.md](docs/api.md)).

## Install

| Way | For |
|---|---|
| `requires "https://github.com/zystem/nim-bearssl-tls#v0.3.23"` (a tag, or its commit) in your `.nimble` | a program that uses it; verify the release first ([docs/verifying-releases.md](docs/verifying-releases.md)) |
| `nimble install bearssl_tls` (the name is in the nimble package list since 2026-12-15) | trying it; it installs the latest release (v0.3.23; that install was not run yet, the one of v0.3.19 was run on 2026-12-19 with an empty nimble directory, an empty `HOME` and an empty working folder: [docs/verifying-releases.md](docs/verifying-releases.md)) (nimble reuses clones in `~/.nimble/pkgcache`, which can be older) |
| `nimble install https://github.com/zystem/nim-bearssl-tls` | trying the head of `main` |
| Without nimble: `--path:` the `src` of a checkout, and `NIM_BEARSSL` (or `--path:`) a checkout of the nim-bearssl fork with its submodule | a build machine with no network ([docs/building.md](docs/building.md)) |

Releases: a release is a tag `vX.Y.Z` signed with the maintainer's SSH key, and nothing else (the library is used from source; v0.3.19 and the releases before it also have files, v0.3.23 is the first without). How to check a tag: [docs/verifying-releases.md](docs/verifying-releases.md). Tags: https://github.com/zystem/nim-bearssl-tls/tags.

## Words

- **ALPN**: the protocol both ends agree to speak inside TLS (`h2`, `http/1.1`). Given to each
  connection; with protocols given, a peer that agrees on none of them is refused.
- **Trust anchor**: a CA certificate the configuration trusts (`addTrustedCa`).
- **Identity**: our certificate chain and private key (`setIdentity`).
- **Resumption**: a new connection that reuses a session made earlier and skips the public-key
  work (TLS 1.2 session ids, TLS 1.3 tickets); `setSessionLifetime`.
- **I/O-free**: the package never touches a socket; your program moves the bytes.

## Documents

All of them, by what you want to do: [docs/README.md](docs/README.md).

| You want to | Read |
|---|---|
| know whether it fits | [docs/faq.md](docs/faq.md), [docs/architecture.md](docs/architecture.md), [docs/threat-model.md](docs/threat-model.md) |
| use it | [docs/guides/blocking-socket.md](docs/guides/blocking-socket.md), [docs/guides/chronos.md](docs/guides/chronos.md), [docs/api.md](docs/api.md), [docs/production.md](docs/production.md) |
| install and build | [docs/building.md](docs/building.md), [docs/supported-versions.md](docs/supported-versions.md), [docs/verifying-releases.md](docs/verifying-releases.md) |
| fix a problem | [docs/troubleshooting.md](docs/troubleshooting.md) |
| report a security problem | [SECURITY.md](SECURITY.md) |
| contribute | [CONTRIBUTING.md](CONTRIBUTING.md), [GOVERNANCE.md](GOVERNANCE.md) |
| see what changed | [CHANGELOG.md](CHANGELOG.md), [docs/upgrading.md](docs/upgrading.md) |

## Status

Version 0.x: the API may still change between minor versions ([docs/upgrading.md](docs/upgrading.md)).
Every pull request runs the tests (Nim 2.2.12 and 2.4.0, plain and `-std=c99`), the tests under
AddressSanitizer, UndefinedBehaviorSanitizer and LeakSanitizer, the lint, the coverage of the
library (at least 80%; 93.0% on 2026-12-14), CodeQL and the DCO check, on Linux x86-64; the tests and the sanitizers also run on Linux arm64
([docs/security-policies.md](docs/security-policies.md)). Not run: other CPUs, other operating
systems, interoperability with other TLS implementations from this repository (the BearSSL fork runs
those). Run by a program that uses the library, not from this repository (2026-12-14, Linux x86-64):
curl and a Go TLS client in mutual TLS 1.3; the Go client agreed X25519MLKEM768; a Python client
(OpenSSL 3.5) without a certificate with `allowNoClientCert`. Not run: the hybrid group with curl,
Go and curl without a certificate, TLS 1.2 against other stacks; the details are in
[CHANGELOG.md](CHANGELOG.md), 0.3.2.
