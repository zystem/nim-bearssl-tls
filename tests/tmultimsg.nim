## Several handshake messages in one record after the handshake (RFC 8446, section 5.1). grpc-java
## (Netty) sends two NewSessionTicket in one record; a client built on BearSSL v0.6.1-tls13.2 or
## older read the first message and then took no input at all (`pushRecords` gave 0 for ever, with
## no error: found by nimgrpc's interoperability run on 2026-12-09; fixed in the fork's
## v0.6.1-tls13.4 and taken by this package in 0.1.3).
##
## The records are made with the sending keys of the server end of the session
## (`ticketRecord`, a probe of gtls.c that exists for this test only) and given to the client, as
## the fork's own TLS13_MULTIMSG test does at the engine level. nim.cfg of this file defines
## gtlsProbe, and the C file is built with -DGTLS_PROBE.

import ./junit
import std/[unittest, os]

# Before the import: Nim notes the C flags of gtls.c when it meets its {.compile.}.
{.passc: "-DGTLS_PROBE".}
import bearssl_tls

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

proc bytes(s: string): seq[byte] =
  result = newSeq[byte](s.len)
  if s.len > 0: copyMem(result[0].addr, s[0].unsafeAddr, s.len)

proc text(b: seq[byte]): string =
  result = newString(b.len)
  if b.len > 0: copyMem(result[0].addr, b[0].unsafeAddr, b.len)

proc feedAll(t: TlsConn; data: seq[byte]; piece: int): bool =
  ## Gives `data` in pieces of `piece` bytes; false if the engine stops taking input before the
  ## end (the fault of the old engine: it took the first message and then nothing).
  var off = 0
  while off < data.len:
    let chunk = data[off ..< min(off + piece, data.len)]
    let n = t.pushRecords(chunk)
    if n == 0: return false
    off += n
  true

proc pump(c, s: TlsConn) =
  for _ in 0 ..< 100:
    let a = c.pullRecords()
    let b = s.pullRecords()
    if a.len == 0 and b.len == 0: break
    discard s.feedAll(a, 4096)
    discard c.feedAll(b, 4096)

proc dataBothWays(c, s: TlsConn): bool =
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

proc session(order: CipherOrder): tuple[c, s: TlsConn] =
  let sc = tlsServerConfig(pem"server.pem", pem"server.key", cipherOrder = order)
  result.c = newClientTls(tlsClientConfig(pem"ca.pem", cipherOrder = order), "localhost", ["h2"])
  result.s = newServerTls(sc, ["h2"])
  pump(result.c, result.s)

suite "several handshake messages in one record":
  for order in [coAesGcmFirst, coChaChaFirst]:
    test "the client takes tickets in one record and still works (" & $order & ")":
      for (count, piece) in [(1, 4096), (2, 4096), (3, 4096), (8, 4096), (2, 1), (2, 7), (3, 64)]:
        checkpoint $count & " tickets, pieces of " & $piece
        let (c, s) = session(order)
        check c.version == tls13
        check c.handshakeDone and s.handshakeDone
        let rec = s.ticketRecord(count)
        check rec.len > 0
        check c.feedAll(rec, piece)
        check not c.isClosed
        check dataBothWays(c, s)
        # and a second record of tickets after the data, then data again
        let rec2 = s.ticketRecord(count)
        check c.feedAll(rec2, piece)
        check dataBothWays(c, s)

  for order in [coAesGcmFirst, coChaChaFirst]:
    for (count, ku, what) in [(1, 1, "a ticket, then a KeyUpdate that asks nothing"),
                              (2, 1, "two tickets, then a KeyUpdate that asks nothing"),
                              (1, 2, "a ticket, then a KeyUpdate that asks for an answer"),
                              (2, 2, "two tickets, then a KeyUpdate that asks for an answer")]:
      test what & " in one record (" & $order & ")":
        let (c, s) = session(order)
        check c.version == tls13
        let rec = s.ticketRecord(count, keyUpdate = ku)
        check rec.len > 0
        check c.feedAll(rec, 4096)
        pump(c, s)                # the answer to a KeyUpdate that asked for one
        check not c.isClosed
        # the client changed its receiving key, and, if asked, its sending key too: data goes both
        # ways under the new keys, then again
        check dataBothWays(c, s)
        check dataBothWays(c, s)
        check not c.isClosed and not s.isClosed

  test "a message after a KeyUpdate in the same record is refused":
    let (c, s) = session(coAesGcmFirst)
    let rec = s.ticketRecord(1, keyUpdate = 3)
    check rec.len > 0
    discard c.feedAll(rec, 4096)
    pump(c, s)
    check c.isClosed
    check c.errorMessage == "TLS error 10"      # BR_ERR_UNEXPECTED
    check not dataBothWays(c, s)

  test "one ticket per record, the way OpenSSL sends them, is the control":
    let (c, s) = session(coAesGcmFirst)
    for _ in 0 ..< 3:
      check c.feedAll(s.ticketRecord(1), 4096)
    check dataBothWays(c, s)

  test "the probe makes nothing for a TLS 1.2 session or a bad count":
    let cc = tlsClientConfig(pem"ca.pem")
    cc.setVersions(tls12, tls12)
    let c = newClientTls(cc, "localhost", ["h2"])
    let s = newServerTls(tlsServerConfig(pem"server.pem", pem"server.key"), ["h2"])
    pump(c, s)
    check s.version == tls12
    check s.ticketRecord(2).len == 0
    let (c3, s3) = session(coAuto)
    check s3.ticketRecord(0).len == 0
    check s3.ticketRecord(9).len == 0
    check s3.ticketRecord(1, keyUpdate = 4).len == 0
    check s.ticketRecord(1, keyUpdate = 1).len == 0
    check c3.version == tls13
