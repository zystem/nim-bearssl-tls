## TLS over blocking sockets (docs/guides/blocking-socket.md): a server on 127.0.0.1 with a port
## the kernel chooses, and a client in a thread of its own. Each side moves the bytes between its
## `TlsConn` and its socket with `drive`. The certificates are the test ones of tests/certs.

import std/[net, os]
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"

type Until = enum
  handshake   ## the handshake is done
  data        ## plaintext from the peer has arrived

proc send(t: TlsConn; s: Socket) =
  ## Sends what the engine has for the network.
  t.flush()
  let records = t.pullRecords()
  if records.len > 0:
    s.send(cast[string](records))

proc drive(t: TlsConn; s: Socket; until: Until): string =
  ## Moves bytes both ways until `until` is reached; returns the plaintext received (for `data`).
  ## Raises TlsError if the handshake or the peer fails, IOError if the peer closes first.
  var buf = newString(16 * 1024)
  var got: seq[byte]
  while true:
    t.send(s)
    t.checkPeer()                       # a failed handshake or peer raises here
    case until
    of handshake:
      if t.handshakeDone: return
    of data:
      t.pullApp(got)
      if got.len > 0: return cast[string](got)
    if t.isClosed: raise newException(IOError, "the TLS session closed")
    let n = s.recv(buf[0].addr, buf.len)
    if n <= 0: raise newException(IOError, "the peer closed the connection")
    discard t.pushRecords(buf.toOpenArrayByte(0, n - 1))

proc write(t: TlsConn; s: Socket; text: string) =
  discard t.pushApp(text.toOpenArrayByte(0, text.high))
  t.send(s)

proc client(port: int) {.thread.} =
  let cfg = tlsClientConfig(readFile(certs / "ca.pem"))
  let s = newSocket(buffered = false)   # recv must return what has arrived, not wait for more
  s.connect("127.0.0.1", Port(port))
  let t = newClientTls(cfg, "localhost", ["h2"])
  discard t.drive(s, handshake)
  t.write(s, "ping")
  echo "client: ", t.version, ", read '", t.drive(s, data), "'"
  t.close()
  t.send(s)          # the close_notify alert
  s.close()

when isMainModule:
  let cfg = tlsServerConfig(readFile(certs / "server.pem"), readFile(certs / "server.key"))
  let listener = newSocket(buffered = false)    # accepted sockets are unbuffered too
  listener.setSockOpt(OptReuseAddr, true)
  listener.bindAddr(Port(0), "127.0.0.1")        # port 0: the kernel picks a free one
  listener.listen()
  var th: Thread[int]
  createThread(th, client, int(listener.getLocalAddr()[1]))
  var conn: Socket
  listener.accept(conn)
  let t = newServerTls(cfg, ["h2"])
  discard t.drive(conn, handshake)
  let got = t.drive(conn, data)
  echo "server: ", t.version, ", ALPN ", t.alpn, ", read '", got, "'"
  t.write(conn, "pong")
  joinThread(th)
  conn.close()
  listener.close()
