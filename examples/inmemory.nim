## A client and a server in one process, with no socket: the records of each are handed to the
## other. Run from the root of the repository: nim c -r examples/inmemory.nim

import std/[os, strutils]
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"

proc feed(t: TlsConn; data: seq[byte]) =
  var rest = data
  while rest.len > 0:
    let n = t.pushRecords(rest)
    if n == 0: break
    rest = rest[n .. ^1]

let client = newClientTls(tlsClientConfig(readFile(certs / "ca.pem")), "localhost", ["http/1.1"])
let server = newServerTls(tlsServerConfig(readFile(certs / "server.pem"),
                                          readFile(certs / "server.key")), ["h2", "http/1.1"])
for _ in 0 ..< 20:                      # the handshake: records back and forth
  server.feed(client.pullRecords())
  client.feed(server.pullRecords())
client.checkPeer()                      # raises TlsError if the server failed a check
echo "version: ", client.version, ", ALPN: ", client.alpn

let hello = "GET / HTTP/1.1\r\n\r\n"
discard client.pushApp(cast[seq[byte]](hello))
client.flush()
server.feed(client.pullRecords())
var got: seq[byte]
server.pullApp(got)
echo "the server read ", got.len, " bytes: ", cast[string](got).escape
