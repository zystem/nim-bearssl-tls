## The engine between two sessions in memory: a client and a server made from their configurations,
## the records of each fed to the other, no socket. Versions, ALPN, names, client certificates and
## resumption, each with TLS 1.3 and with TLS 1.2 where both apply.

import ./junit
import std/[unittest, os, strutils]
import bearssl_tls

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

proc feed(t: TlsConn; data: seq[byte]) =
  var rest = data
  while rest.len > 0:
    let n = t.pushRecords(rest)
    if n == 0: break
    rest = rest[n .. ^1]

proc pump(c, s: TlsConn) =
  ## Moves records both ways until neither side has any to send.
  for _ in 0 ..< 100:
    let a = c.pullRecords()
    let b = s.pullRecords()
    if a.len == 0 and b.len == 0: break
    s.feed(a)
    c.feed(b)

proc reason(t: TlsConn): string =
  ## "" if the peer passed, else the text of the TlsError.
  try:
    t.checkPeer()
  except TlsError as e:
    result = e.msg

proc bytes(s: string): seq[byte] =
  result = newSeq[byte](s.len)
  if s.len > 0: copyMem(result[0].addr, s[0].unsafeAddr, s.len)

proc text(b: seq[byte]): string =
  result = newString(b.len)
  if b.len > 0: copyMem(result[0].addr, b[0].unsafeAddr, b.len)

proc roundTrip(c, s: TlsConn): bool =
  ## Plaintext goes from the client to the server and back.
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

proc versions(min, max: TlsVersion): tuple[c, s: TlsConfig] =
  ## A client and a server configuration (EC server key, no client certificate) with these
  ## versions. The server is given them; the client keeps 1.2 to 1.3 unless `max` is 1.2 (a client
  ## whose lowest version is 1.3 is its own case: see "versions").
  result.c = tlsClientConfig(pem"ca.pem")
  result.s = tlsServerConfig(pem"server.pem", pem"server.key")
  result.c.setVersions(tls12, max)
  result.s.setVersions(min, max)

suite "versions":
  test "by default both ends have 1.2 and 1.3, and 1.3 is used":
    let cc = tlsClientConfig(pem"ca.pem")
    let sc = tlsServerConfig(pem"server.pem", pem"server.key")
    let c = newClientTls(cc, "localhost", ["h2"])
    let s = newServerTls(sc, ["h2"])
    check c.version == tlsNone
    pump(c, s)
    check c.reason == ""
    check s.reason == ""
    check c.version == tls13
    check s.version == tls13
    check roundTrip(c, s)

  test "a client that allows only 1.2 gets 1.2 from a server that has both":
    let cc = tlsClientConfig(pem"ca.pem")
    cc.setVersions(tls12, tls12)
    let c = newClientTls(cc, "localhost", ["h2"])
    let s = newServerTls(tlsServerConfig(pem"server.pem", pem"server.key"), ["h2"])
    pump(c, s)
    check c.reason == ""
    check c.version == tls12
    check s.version == tls12
    check roundTrip(c, s)

  test "a client that requires 1.3 is refused by a server that has only 1.2":
    let cc = tlsClientConfig(pem"ca.pem")
    cc.setVersions(tls13, tls13)
    let sc = tlsServerConfig(pem"server.pem", pem"server.key")
    sc.setVersions(tls12, tls12)
    let c = newClientTls(cc, "localhost", ["h2"])
    let s = newServerTls(sc, ["h2"])
    pump(c, s)
    check not (c.handshakeDone and s.handshakeDone)
    check c.reason.len > 0
    check s.reason.len > 0
    check c.version == tlsNone
    checkpoint "client: " & c.reason & "; server: " & s.reason

  test "a client that allows only 1.3 gets 1.3 from a server that has both":
    let cc = tlsClientConfig(pem"ca.pem")
    cc.setVersions(tls13, tls13)
    let c = newClientTls(cc, "localhost", ["h2"])
    let s = newServerTls(tlsServerConfig(pem"server.pem", pem"server.key"), ["h2"])
    pump(c, s)
    check c.reason == ""
    check s.reason == ""
    check c.version == tls13
    check roundTrip(c, s)

  test "a server that allows only 1.3 gets 1.3 from a client that has both":
    let sc = tlsServerConfig(pem"server.pem", pem"server.key")
    sc.setVersions(tls13, tls13)
    let c = newClientTls(tlsClientConfig(pem"ca.pem"), "localhost", ["h2"])
    let s = newServerTls(sc, ["h2"])
    pump(c, s)
    check c.reason == ""
    check s.version == tls13
    check roundTrip(c, s)

  test "a range that is not one is refused, and so is a change once in use":
    let cc = tlsClientConfig(pem"ca.pem")
    expect TlsError: cc.setVersions(tls13, tls12)
    expect TlsError: cc.setVersions(tlsNone, tls13)
    discard newClientTls(cc, "localhost", [])
    expect TlsError: cc.setVersions(tls12, tls12)

suite "ALPN":
  for v in [tls13, tls12]:
    test "both ends with h2 agree on h2 (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "localhost", ["h2"])
      let s = newServerTls(sc, ["h2"])
      pump(c, s)
      check c.reason == ""
      check s.reason == ""
      check c.alpn == "h2"
      check s.alpn == "h2"
      check roundTrip(c, s)

    test "a client with http/1.1 and a server with h2 and http/1.1 agree on http/1.1 (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "localhost", ["http/1.1"])
      let s = newServerTls(sc, ["h2", "http/1.1"])
      pump(c, s)
      check c.reason == ""
      check s.reason == ""
      check c.alpn == "http/1.1"
      check roundTrip(c, s)

    test "neither end with ALPN: no protocol, and data moves (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "localhost", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == ""
      check s.reason == ""
      check c.alpn == ""
      check roundTrip(c, s)

    test "a client with ALPN and a server without: the server ignores it, the client refuses (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "localhost", ["h2"])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == "peer did not negotiate ALPN h2"
      check c.pushApp(bytes"ping") == 0

    test "a client without ALPN is refused by a server that requires h2 (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "localhost", [])
      let s = newServerTls(sc, ["h2"])
      pump(c, s)
      check s.reason == "peer did not negotiate ALPN h2"
      check c.reason.len > 0
      checkpoint "client: " & c.reason

    test "no common protocol: both ends fail (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "localhost", ["h2"])
      let s = newServerTls(sc, ["http/1.1"])
      pump(c, s)
      check c.reason.len > 0
      check s.reason.len > 0
      checkpoint "client: " & c.reason & "; server: " & s.reason

  test "a list that does not fit is refused":
    let cc = tlsClientConfig(pem"ca.pem")
    expect TlsError: discard newClientTls(cc, "localhost", ["a", "b", "c", "d", "e", "f", "g", "h", "i"])
    expect TlsError: discard newClientTls(cc, "localhost", [""])
    expect TlsError: discard newClientTls(cc, "localhost", ['x'.repeat(256)])
    let ok = newClientTls(cc, "localhost", ['x'.repeat(255), "h2"])
    check ok != nil

suite "the server's certificate":
  for v in [tls13, tls12]:
    test "an IP address is checked against the iPAddress entries (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "127.0.0.1", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == ""

    test "a name that is not in the certificate is refused (" & $v & ")":
      let (cc, sc) = versions(v, v)
      let c = newClientTls(cc, "example.com", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == "TLS: server name does not match the certificate"

    test "a certificate from a CA the client does not trust is refused (" & $v & ")":
      let cc = tlsClientConfig(pem"ca.pem")
      let sc = tlsServerConfig(pem"rogue.pem", pem"rogue.key")
      cc.setVersions(tls12, v)
      sc.setVersions(v, v)
      let c = newClientTls(cc, "localhost", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == "TLS: certificate not signed by a trusted CA"

    test "an RSA server key works too (" & $v & ")":
      let cc = tlsClientConfig(pem"ca.pem")
      let sc = tlsServerConfig(pem"rsaserver.pem", pem"rsaserver.key")
      cc.setVersions(tls12, v)
      sc.setVersions(v, v)
      let c = newClientTls(cc, "localhost", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == ""
      check c.version == v
      check roundTrip(c, s)

suite "client certificates":
  for v in [tls13, tls12]:
    test "a client with a certificate of the trusted CA gets through, and the server sees it (" & $v & ")":
      let cc = tlsClientConfig(pem"ca.pem", pem"client.pem", pem"client.key")
      let sc = tlsServerConfig(pem"server.pem", pem"server.key", clientCaPem = pem"ca.pem")
      cc.setVersions(tls12, v)
      sc.setVersions(v, v)
      let c = newClientTls(cc, "localhost", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check c.reason == ""
      check s.reason == ""
      check s.peerCert.len > 0
      check roundTrip(c, s)

    test "a client without a certificate is refused (" & $v & ")":
      let cc = tlsClientConfig(pem"ca.pem")
      let sc = tlsServerConfig(pem"server.pem", pem"server.key", clientCaPem = pem"ca.pem")
      cc.setVersions(tls12, v)
      sc.setVersions(v, v)
      let c = newClientTls(cc, "localhost", [])
      let s = newServerTls(sc, [])
      pump(c, s)
      check s.reason.len > 0
      check s.peerCert.len == 0
      checkpoint "client: " & c.reason & "; server: " & s.reason

suite "resumption":
  for v in [tls13, tls12]:
    test "the second connection resumes, the first does not (" & $v & ")":
      let (cc, sc) = versions(v, v)
      var seen: seq[bool]
      for round in 0 ..< 2:
        let c = newClientTls(cc, "localhost", ["h2"])
        let s = newServerTls(sc, ["h2"])
        pump(c, s)
        check c.reason == ""
        check roundTrip(c, s)        # with 1.3 the ticket comes after the handshake
        seen.add c.resumed
        check c.resumed == s.resumed
      check seen == @[false, true]

    test "lifetime 0 turns it off (" & $v & ")":
      let sc = tlsServerConfig(pem"server.pem", pem"server.key")
      sc.setVersions(v, v)
      let cc0 = tlsClientConfig(pem"ca.pem")
      cc0.setSessionLifetime(0)
      cc0.setVersions(tls12, v)
      for round in 0 ..< 2:
        let c = newClientTls(cc0, "localhost", ["h2"])
        let s = newServerTls(sc, ["h2"])
        pump(c, s)
        check roundTrip(c, s)
        if round == 1: check not c.resumed
