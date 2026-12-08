# bearssl_tls

TLS 1.3 and 1.2 for Nim, client and server, on BearSSL, without I/O: your program moves the bytes
between a connection object and its socket, so the same code works with threads and blocking
sockets, with an event loop (chronos, asyncdispatch), or with no socket at all.

**Use it** when you want TLS in a small or static binary without OpenSSL, need TLS 1.3, and can
drive a socket yourself (or already have a transport that does). It checks the peer's certificate
chain and name (DNS names, and IP addresses in the iPAddress entries), offers or requires ALPN
protocols of your choice, and can require client certificates.

**Do not use it** when you need: a ready HTTPS client (this is the layer under one); revocation
by CRL or OCSP (there is a deny list of certificate fingerprints instead); TLS 1.1 or older; a
platform other than Linux (only Linux x86-64 has been run); a stable API (the version is 0.x).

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

Next: the API is documented in the module itself ([src/bearssl_tls.nim](src/bearssl_tls.nim));
[nimgrpc's adapters](https://github.com/zystem/nimgrpc/tree/main/src/nimgrpc/h2) drive it over
blocking sockets and over chronos.

## Install

| Way | For |
|---|---|
| `requires "https://github.com/zystem/nim-bearssl-tls#<commit or tag>"` in your `.nimble` | a program that uses it; pin a tag or a commit |
| `nimble install https://github.com/zystem/nim-bearssl-tls` | trying it |
| Without nimble: `--path:` the `src` of a checkout, and `NIM_BEARSSL` (or `--path:`) a checkout of the nim-bearssl fork with its submodule | a build machine with no network |

There is no release yet: pin a commit.

## Words

- **ALPN**: the protocol both ends agree to speak inside TLS (`h2`, `http/1.1`). Given to each
  connection; with protocols given, a peer that agrees on none of them is refused.
- **Trust anchor**: a CA certificate the configuration trusts (`addTrustedCa`).
- **Identity**: our certificate chain and private key (`setIdentity`).
- **Resumption**: a new connection that reuses a session made earlier and skips the public-key
  work (TLS 1.2 session ids, TLS 1.3 tickets); `setSessionLifetime`.

## Documents

| You want to | Read |
|---|---|
| know what it does and does not | this page; the comments of [src/bearssl_tls.nim](src/bearssl_tls.nim) and [src/bearssl_tls/gtls.c](src/bearssl_tls/gtls.c) |
| run the tests | below |
| see what changed | [CHANGELOG.md](CHANGELOG.md) |
| report a problem | [SECURITY.md](SECURITY.md) for anything that weakens TLS; an issue for the rest |

## Tests

```sh
nimble test    # the tests; each program also writes build/junit/plain/<name>.xml
nimble asan    # the same under AddressSanitizer, UndefinedBehaviorSanitizer and LeakSanitizer
nimble lint    # style check and warnings: nothing may be reported
```

`tools/check_junit.py` reads the XML files with a parser; a missing or unclosed file, a failed
case or a skipped one is a failure (`nimble asan` lets `twipe` skip: it wraps `free`, which the
sanitizer owns; `nimble test` runs it). Before `nimble asan` on Linux check that
`/proc/sys/vm/mmap_rnd_bits` is 28 or less: above that, an AddressSanitizer binary of an older
libasan crashes at start now and then.

Run on 2026-12-08 on Linux x86-64 (gcc 13.3 for `test`, clang 18 for `asan`, Nim 2.4.0): every test
passes but one, "a client that allows only 1.3 gets 1.3 from a server that has both": a client
whose lowest version is TLS 1.3 cannot connect, an error of the BearSSL fork (reported to it on
2026-12-08). The default range (1.2 and 1.3) and a server with only 1.3 work. Not run: CI, other
CPUs, other operating systems, against other TLS implementations.
