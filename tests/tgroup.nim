## The key-exchange group of a connection (`keyExchangeGroup`) and the hybrid group X25519MLKEM768
## (`enableMlkem768`, `requireHybridGroup`): in memory, a client and a server of this package, with
## TLS 1.3 and TLS 1.2, with and without a client certificate, with resumption.

import ./junit
import std/[unittest, os, strutils]
import bearssl_tls

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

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

type Mode = enum mOff, mOn, mRequired

proc configs(cm, sm: Mode; v = tls13; mutual = false): tuple[c, s: TlsConfig] =
  result.c = if mutual: tlsClientConfig(pem"ca.pem", pem"client.pem", pem"client.key")
             else: tlsClientConfig(pem"ca.pem")
  result.s = if mutual: tlsServerConfig(pem"server.pem", pem"server.key", clientCaPem = pem"ca.pem")
             else: tlsServerConfig(pem"server.pem", pem"server.key")
  result.c.setVersions(tls12, v)
  result.s.setVersions(tls12, v)
  case cm
  of mOff: discard
  of mOn: result.c.enableMlkem768()
  of mRequired: result.c.requireHybridGroup()
  case sm
  of mOff: discard
  of mOn: result.s.enableMlkem768()
  of mRequired: result.s.requireHybridGroup()

proc connect(cfg: tuple[c, s: TlsConfig]): tuple[c, s: TlsConn] =
  result.c = newClientTls(cfg.c, "localhost", ["h2"])
  result.s = newServerTls(cfg.s, ["h2"])
  pump(result.c, result.s)

suite "the key-exchange group":
  test "before the handshake there is none":
    let cfg = configs(mOff, mOff)
    let c = newClientTls(cfg.c, "localhost", ["h2"])
    check c.keyExchangeGroup == kxNone

  test "by default TLS 1.3 uses x25519, and the hybrid group is not offered":
    let (c, s) = connect(configs(mOff, mOff))
    check c.reason == ""
    check s.reason == ""
    check c.keyExchangeGroup == kxX25519
    check s.keyExchangeGroup == kxX25519
    check roundTrip(c, s)

  test "TLS 1.2 reports the curve of its ECDHE":
    let (c, s) = connect(configs(mOff, mOff, tls12))
    check c.reason == ""
    check c.version == tls12
    check c.keyExchangeGroup in {kxX25519, kxSecp256r1, kxSecp384r1}
    check c.keyExchangeGroup == s.keyExchangeGroup

  test "the group has its name":
    check $kxX25519Mlkem768 == "X25519MLKEM768"
    check $kxX25519 == "x25519"

suite "X25519MLKEM768":
  test "both ends have it on: it is used, and data goes both ways":
    let (c, s) = connect(configs(mOn, mOn))
    check c.reason == ""
    check s.reason == ""
    check c.version == tls13
    check c.keyExchangeGroup == kxX25519Mlkem768
    check s.keyExchangeGroup == kxX25519Mlkem768
    check roundTrip(c, s)

  test "one end only: the groups of before":
    for (cm, sm) in [(mOn, mOff), (mOff, mOn)]:
      let (c, s) = connect(configs(cm, sm))
      check c.reason == ""
      check s.reason == ""
      check c.keyExchangeGroup == kxX25519
      check s.keyExchangeGroup == kxX25519
      check roundTrip(c, s)

  test "with a client certificate":
    let (c, s) = connect(configs(mOn, mOn, mutual = true))
    check c.reason == ""
    check s.reason == ""
    check c.keyExchangeGroup == kxX25519Mlkem768
    check s.peerCert.len > 0
    check roundTrip(c, s)

  test "a configuration that allows TLS 1.2 only ignores it":
    let cfg = configs(mOn, mOn, tls12)
    cfg.c.setVersions(tls12, tls12)
    cfg.s.setVersions(tls12, tls12)
    let (c, s) = connect(cfg)
    check c.reason == ""
    check c.version == tls12
    check c.keyExchangeGroup != kxX25519Mlkem768
    check roundTrip(c, s)

  test "a resumed TLS 1.3 session makes its key exchange again":
    let cfg = configs(mOn, mOn)
    let (c1, s1) = connect(cfg)
    check c1.reason == ""
    check roundTrip(c1, s1)
    let (c2, s2) = connect(cfg)
    check c2.reason == ""
    checkpoint "resumed: " & $c2.resumed
    check c2.keyExchangeGroup == kxX25519Mlkem768
    check roundTrip(c2, s2)

  test "many sessions in a row: nothing of the work area is left in use":
    let cfg = configs(mOn, mOn)
    for _ in 0 ..< 30:
      let (c, s) = connect(cfg)
      check c.keyExchangeGroup == kxX25519Mlkem768
      check roundTrip(c, s)

suite "requireHybridGroup":
  test "both ends: it works":
    let (c, s) = connect(configs(mRequired, mRequired))
    check c.reason == ""
    check s.reason == ""
    check s.keyExchangeGroup == kxX25519Mlkem768
    check roundTrip(c, s)

  test "a server that requires it, a client that does not have it: the server refuses it":
    let (c, s) = connect(configs(mOff, mRequired))
    check s.reason.len > 0
    check "X25519MLKEM768" in s.reason
    check s.pushApp(bytes"x") == 0
    expect TlsError:
      var got: seq[byte]
      s.pullApp(got)

  test "a client that requires it, a server that does not have it: the client refuses it":
    let (c, s) = connect(configs(mRequired, mOff))
    check c.reason.len > 0
    check c.pushApp(bytes"x") == 0
    let first = c.reason
    check c.reason == first             # a failure is final: asking again says the same
    discard s

  test "TLS 1.2 is refused, because it has no hybrid group":
    let (c, s) = connect(configs(mRequired, mRequired, tls12))
    check c.reason.len > 0
    check s.reason.len > 0
    check c.pushApp(bytes"x") == 0
    check s.pushApp(bytes"x") == 0

  test "the requirement is not lowered by enableMlkem768":
    let cfg = configs(mOff, mOff)
    cfg.s.requireHybridGroup()
    cfg.s.enableMlkem768(false)
    cfg.s.enableMlkem768()
    let (c, s) = connect(cfg)
    check s.reason.len > 0
    discard c

  test "turning it off again":
    let cfg = configs(mOff, mOff)
    cfg.s.requireHybridGroup()
    cfg.s.requireHybridGroup(false)
    let (c, s) = connect(cfg)
    check s.reason == ""
    check s.keyExchangeGroup == kxX25519
    discard c

  test "the setters refuse a configuration that is in use":
    let cfg = configs(mOn, mOn)
    discard connect(cfg)
    expect TlsError: cfg.c.enableMlkem768(false)
    expect TlsError: cfg.s.requireHybridGroup()
