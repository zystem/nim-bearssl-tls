## The server that tlsfuzzer talks to (docs/tlsfuzzer.md): the test certificate of tests/certs,
## on 127.0.0.1, each connection in a child process. It behaves as the scripts expect of a server
## (see `serve`). It is a test tool, not an example of a server.
##
## Usage: tlsfuzzer_server PORT [ec|rsa] [tls12|tls13|both]
##   nim c -d:release -o:build/tlsfuzzer/server tests/tlsfuzzer_server.nim
import std/[net, os, strutils, posix]
import bearssl_tls

const certs = currentSourcePath.parentDir / "certs"

proc send(t: TlsConn; s: Socket) =
  t.flush()
  let records = t.pullRecords()
  if records.len > 0:
    try: s.send(cast[string](records))
    except OSError: discard            # the peer is gone: nothing more to say to it

proc serve(cfg: TlsConfig; s: Socket) =
  ## The behaviour that the scripts expect of a server (the same as the one of the BearSSL tree):
  ## the application data is echoed when what has been read ends with a newline (several scripts
  ## send a line in pieces), until the peer closes; after an error the alert goes out and the rest
  ## of what the peer sends is read and dropped (some probes send megabytes after the point where
  ## the alert is due) until nothing comes for 300 ms, and the connection is closed.
  let t = newServerTls(cfg, [])
  var buf = newString(16 * 1024)
  var inbuf: seq[byte]                 # bytes from the peer that the engine has not taken yet
  var pending: seq[byte]               # application data read and not yet echoed
  var failed = false
  while true:
    t.send(s)
    if not failed:
      try: t.checkPeer()               # a failed handshake or peer raises here
      except TlsError: failed = true
    if failed: inbuf.setLen(0)
    elif t.isClosed: break
    else:
      t.pullApp(pending)
      if pending.len > 0 and pending[^1] == byte('\n'):
        discard t.pushApp(pending)
        pending.setLen(0)
        continue
      if inbuf.len > 0:
        let took = int(t.pushRecords(inbuf))
        if took > 0:
          inbuf = inbuf[took .. ^1]
          continue                     # the engine moved: send, check and read its output again
    var n = 0
    try:
      # after an error: read what is still on its way and close when nothing comes for a moment
      n = if failed: s.recv(buf[0].addr, buf.len, 300) else: s.recv(buf[0].addr, buf.len)
    except OSError, TimeoutError: break
    if n <= 0: break                   # the peer closed
    if not failed: inbuf.add buf.toOpenArrayByte(0, n - 1)
  t.send(s)

when isMainModule:
  if paramCount() < 1: quit "usage: tlsfuzzer_server PORT [ec|rsa] [tls12|tls13|both]"
  let port = parseInt(paramStr(1))
  doAssert port < 32768, "the port must be outside the ephemeral range"
  let kind = if paramCount() >= 2: paramStr(2) else: "ec"
  let versions = if paramCount() >= 3: paramStr(3) else: "both"
  let (cert, key) = case kind
    of "ec": ("server.pem", "server.key")
    of "rsa": ("rsaserver.pem", "rsaserver.key")
    else: quit "the key is ec or rsa"
  let cfg = tlsServerConfig(readFile(certs / cert), readFile(certs / key))
  case versions
  of "tls12": cfg.setVersions(tls12, tls12)
  of "tls13": cfg.setVersions(tls13, tls13)
  of "both": cfg.setVersions(tls12, tls13)
  else: quit "the versions are tls12, tls13 or both"
  let listener = newSocket(buffered = false)
  listener.setSockOpt(OptReuseAddr, true)
  listener.bindAddr(Port(port), "127.0.0.1")
  listener.listen()
  echo "tlsfuzzer_server: ", kind, " ", versions, " on 127.0.0.1:", port
  stdout.flushFile()
  signal(SIGCHLD, SIG_IGN)            # the children are not waited for
  while true:
    var client: Socket
    listener.accept(client)
    # each connection in a child process: a script that leaves one hanging must not stop the next
    # test, and a child that is still there after 300 s is stopped
    let pid = fork()
    if pid == 0:
      listener.close()
      discard alarm(300)
      try: serve(cfg, client)
      except CatchableError as e: echo "connection: ", e.msg
      client.close()
      quit(0)
    client.close()
