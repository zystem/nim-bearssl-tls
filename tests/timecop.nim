## TIMECOP scenarios, run one at a time under Valgrind by `python3 tools/timecop.py` (not a test of
## its own: it prints "ok" and exits 0, and the verdict is what memcheck reported).
##
## gtls.c is built here with -DGTLS_TIMECOP: after `setIdentity` the bytes of our private key are
## undefined for Valgrind, so a branch or a memory address that depends on them is an error;
## signatures and the flag that says a signature worked are declared public where they leave the
## key. Each scenario is a whole handshake, so the signing of the TLS version and of the key kind
## in it is what runs. Data goes both ways afterwards.
##
## What this covers: our long-term private key (RSA: p, q, dp, dq, iq; EC: x) in the code BearSSL
## and gtls.c run with it. What it does not: the ephemeral keys, the shared secret and the record
## keys (made inside the engine from the random numbers; they are not ours to mark), the AEAD tags
## and the comparison of Finished, which are BearSSL's. A scenario that did not run says so.

{.passc: "-DGTLS_TIMECOP".}   # before the import: Nim notes the flags of gtls.c when it meets it
import std/[os, strutils]
import bearssl_tls

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

proc feed(t: TlsConn; data: seq[byte]) =
  var rest = data
  while rest.len > 0:
    let n = t.pushRecords(rest)
    if n == 0: break
    rest = rest[n .. ^1]

proc run(version: TlsVersion; key: string; mutual: bool) =
  ## `key`: "ec" or "rsa", the kind of the server's key; `mutual`: the client has a key too (EC).
  let (cert, keyFile) = if key == "rsa": ("rsaserver.pem", "rsaserver.key")
                        else: ("server.pem", "server.key")
  let cc = if mutual: tlsClientConfig(pem"ca.pem", pem"client.pem", pem"client.key")
           else: tlsClientConfig(pem"ca.pem")
  let sc = if mutual: tlsServerConfig(pem(cert), pem(keyFile), clientCaPem = pem"ca.pem")
           else: tlsServerConfig(pem(cert), pem(keyFile))
  for c in [cc, sc]: c.setVersions(version, version)
  let client = newClientTls(cc, "localhost", ["h2"])
  let server = newServerTls(sc, ["h2"])
  for _ in 0 ..< 20:
    server.feed(client.pullRecords())
    client.feed(server.pullRecords())
  client.checkPeer()
  server.checkPeer()
  doAssert client.handshakeDone and server.handshakeDone, "the handshake did not finish"
  doAssert client.version == version
  doAssert client.pushApp(cast[seq[byte]]("ping")) == 4
  client.flush()
  server.feed(client.pullRecords())
  var got: seq[byte]
  server.pullApp(got)
  doAssert got.len == 4
  doAssert server.pushApp(cast[seq[byte]]("pong")) == 4
  server.flush()
  client.feed(server.pullRecords())
  var back: seq[byte]
  client.pullApp(back)
  doAssert back.len == 4
  client.close(); server.close()

proc gtls_timecop_selftest(what: cint): cint {.importc, cdecl.}

when isMainModule:
  if paramCount() != 1: quit "usage: timecop SCENARIO (tls13-ec, tls12-rsa, tls13-mutual-ec, ...)"
  if paramStr(1) == "selftest-leaky":        # must be reported by Valgrind
    discard gtls_timecop_selftest(0)
    echo "ok selftest-leaky"; quit 0
  if paramStr(1) == "selftest-ct-eq":        # must not be: our ct_eq on a secret
    doAssert gtls_timecop_selftest(1) == 1
    echo "ok selftest-ct-eq"; quit 0
  let parts = paramStr(1).split('-')
  doAssert parts.len >= 2 and parts[0] in ["tls12", "tls13"], "unknown scenario"
  let mutual = "mutual" in parts
  run(if parts[0] == "tls13": tls13 else: tls12, parts[^1], mutual)
  echo "ok ", paramStr(1)
