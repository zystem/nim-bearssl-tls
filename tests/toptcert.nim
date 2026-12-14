## A server that asks for a client certificate and does not require one (`allowNoClientCert`): a
## client that shows none is let in with no identity, a client that shows a good certificate has its
## identity, and a client that shows a certificate that does not pass is refused as before. In
## memory, TLS 1.3 and TLS 1.2.

import ./junit
import std/[unittest, os, base64, strutils]
import bearssl_tls
import bearssl_tls/peerid

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

proc derOf(name: string): seq[byte] =
  var body = ""
  for l in pem(name).splitLines:
    if l.len > 0 and not l.startsWith("-----"): body.add l
  for c in base64.decode(body): result.add byte(c)

proc bytes(s: string): seq[byte] =
  result = newSeq[byte](s.len)
  if s.len > 0: copyMem(result[0].addr, s[0].unsafeAddr, s.len)

proc text(b: seq[byte]): string =
  result = newString(b.len)
  if b.len > 0: copyMem(result[0].addr, b[0].unsafeAddr, b.len)

proc feed(t: TlsConn; data: seq[byte]) =
  var rest = data
  while rest.len > 0:
    let n = t.pushRecords(rest)
    if n == 0: break
    rest = rest[n .. ^1]

proc pump(c, s: TlsConn) =
  for _ in 0 ..< 100:
    let a = c.pullRecords()
    let b = s.pullRecords()
    if a.len == 0 and b.len == 0: break
    s.feed(a)
    c.feed(b)

proc reason(t: TlsConn): string =
  try:
    t.checkPeer()
  except TlsError as e:
    result = e.msg

proc roundTrip(c, s: TlsConn): bool =
  if c.pushApp(bytes"ping") != 4: return false
  c.flush()
  pump(c, s)
  var got: seq[byte]
  s.pullApp(got)
  if got.text != "ping": return false
  if s.pushApp(bytes"pong") != 4: return false
  s.flush()
  pump(c, s)
  got.setLen(0)
  c.pullApp(got)
  got.text == "pong"

type Client = enum cNone, cGood, cRogue

proc clientConfig(who: Client; v: TlsVersion): TlsConfig =
  result = case who
           of cNone: tlsClientConfig(pem"ca.pem")
           of cGood: tlsClientConfig(pem"ca.pem", pem"client.pem", pem"client.key")
           of cRogue: tlsClientConfig(pem"ca.pem", pem"rogue.pem", pem"rogue.key")
  result.setVersions(tls12, v)

proc serverConfig(optional: bool; v: TlsVersion): TlsConfig =
  result = tlsServerConfig(pem"server.pem", pem"server.key", clientCaPem = pem"ca.pem")
  if optional: result.allowNoClientCert()
  result.setVersions(tls12, v)

proc connect(cc, sc: TlsConfig): tuple[c, s: TlsConn] =
  result.c = newClientTls(cc, "localhost", ["h2"])
  result.s = newServerTls(sc, ["h2"])
  pump(result.c, result.s)

for v in [tls13, tls12]:
  suite "optional client certificate, " & $v:
    test "by default a client without a certificate is refused (the control)":
      let (c, s) = connect(clientConfig(cNone, v), serverConfig(false, v))
      check s.reason == "TLS: the client presented no certificate"
      check s.pushApp(bytes"x") == 0
      discard c

    test "a client without a certificate is let in, with no identity":
      let (c, s) = connect(clientConfig(cNone, v), serverConfig(true, v))
      check c.reason == ""
      check s.reason == ""
      check c.version == v
      check s.peerCert.len == 0
      let id = parsePeerCert(s.peerCert)
      check not id.authenticated
      check id.subject == ""
      check roundTrip(c, s)

    test "a client with a good certificate has its identity":
      let (c, s) = connect(clientConfig(cGood, v), serverConfig(true, v))
      check c.reason == ""
      check s.reason == ""
      check s.peerCert == derOf("client.pem")
      check parsePeerCert(s.peerCert).authenticated
      check roundTrip(c, s)

    test "a certificate of another CA is refused, and no data moves":
      let (c, s) = connect(clientConfig(cRogue, v), serverConfig(true, v))
      check s.reason.len > 0
      check s.peerCert.len == 0
      check s.pushApp(bytes"x") == 0
      expect TlsError:
        var got: seq[byte]
        s.pullApp(got)
      let first = s.reason
      check s.reason == first          # final
      discard c

    test "a certificate on the deny list is refused too":
      let sc = serverConfig(true, v)
      sc.denyCertificate(parsePeerCert(derOf("client.pem")).fingerprint)
      let (c, s) = connect(clientConfig(cGood, v), sc)
      check s.reason.len > 0
      check s.peerCert.len == 0
      check s.pushApp(bytes"x") == 0
      discard c

    test "sessions: a client with a certificate keeps its identity, one without gets none":
      let sc = serverConfig(true, v)
      let good = clientConfig(cGood, v)
      let (c1, s1) = connect(good, sc)
      check c1.reason == ""
      check roundTrip(c1, s1)
      let (c2, s2) = connect(good, sc)       # may be resumed
      check s2.reason == ""
      check s2.peerCert == derOf("client.pem")
      check roundTrip(c2, s2)
      let none = clientConfig(cNone, v)
      for _ in 0 ..< 3:
        let (c3, s3) = connect(none, sc)
        check s3.reason == ""
        check s3.peerCert.len == 0           # never the identity of the client before it
        check roundTrip(c3, s3)

    test "a client without a certificate is not resumed as somebody":
      let sc = serverConfig(true, v)
      let none = clientConfig(cNone, v)
      for _ in 0 ..< 3:
        let (c, s) = connect(none, sc)
        check s.peerCert.len == 0
        check not parsePeerCert(s.peerCert).authenticated
        discard c

suite "the setter":
  test "once in use it refuses, and without requireClientCert it does nothing":
    let sc = serverConfig(true, tls13)
    discard connect(clientConfig(cNone, tls13), sc)
    expect TlsError: sc.allowNoClientCert(false)
    let plain = tlsServerConfig(pem"server.pem", pem"server.key")   # asks for nothing
    plain.allowNoClientCert()
    let (c, s) = connect(clientConfig(cGood, tls13), plain)
    check c.reason == ""
    check s.reason == ""
    check s.peerCert.len == 0
