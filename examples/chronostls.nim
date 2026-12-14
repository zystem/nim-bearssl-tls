## TLS over chronos (docs/guides/chronos.md): a server on 127.0.0.1 with a port the kernel chooses,
## and a client in the same event loop. Each side moves the bytes between its `TlsConn` and its
## `StreamTransport` with `drive`; the loop is the one of examples/socket.nim, with `await` where
## that one blocks. The certificates are the test ones of tests/certs.

import std/os
import chronos
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"

type Until = enum
  handshake   ## the handshake is done
  data        ## plaintext from the peer has arrived

proc send(t: TlsConn; s: StreamTransport) {.async.} =
  ## Sends what the engine has for the network.
  t.flush()
  let records = t.pullRecords()
  if records.len > 0:
    discard await s.write(records)

proc drive(t: TlsConn; s: StreamTransport; until: Until): Future[string] {.async.} =
  ## Moves bytes both ways until `until` is reached; returns the plaintext received (for `data`).
  ## Raises TlsError if the handshake or the peer fails, IOError if the peer closes first.
  var buf = newSeq[byte](16 * 1024)
  var got: seq[byte]
  while true:
    await t.send(s)
    t.checkPeer()                       # a failed handshake or peer raises here
    case until
    of handshake:
      if t.handshakeDone: return ""
    of data:
      t.pullApp(got)
      if got.len > 0: return cast[string](got)
    if t.isClosed: raise newException(IOError, "the TLS session closed")
    let n = await s.readOnce(addr buf[0], buf.len)    # what has arrived, at least one byte
    if n <= 0: raise newException(IOError, "the peer closed the connection")
    discard t.pushRecords(buf.toOpenArray(0, n - 1))

proc write(t: TlsConn; s: StreamTransport; text: string) {.async.} =
  discard t.pushApp(text.toOpenArrayByte(0, text.high))
  await t.send(s)

proc client(port: Port) {.async.} =
  let cfg = tlsClientConfig(readFile(certs / "ca.pem"))
  let s = await connect(initTAddress("127.0.0.1", port))
  let t = newClientTls(cfg, "localhost", ["h2"])
  discard await t.drive(s, handshake)
  await t.write(s, "ping")
  echo "client: ", t.version, ", read '", await t.drive(s, data), "'"
  t.close()
  await t.send(s)          # the close_notify alert
  await s.closeWait()

proc serve() {.async.} =
  let cfg = tlsServerConfig(readFile(certs / "server.pem"), readFile(certs / "server.key"))
  let listener = createStreamServer(initTAddress("127.0.0.1", Port(0)), flags = {ReuseAddr})
  let clientDone = client(listener.localAddress().port)   # the client runs in this loop
  let conn = await listener.accept()
  let t = newServerTls(cfg, ["h2"])
  discard await t.drive(conn, handshake)
  let got = await t.drive(conn, data)
  echo "server: ", t.version, ", ALPN ", t.alpn, ", read '", got, "'"
  await t.write(conn, "pong")
  await clientDone
  await conn.closeWait()
  await listener.closeWait()

when isMainModule:
  waitFor serve()
