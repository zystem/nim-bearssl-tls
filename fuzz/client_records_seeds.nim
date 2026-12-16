## Writes the seed corpus of fuzz/client_records.nim: for each of its eight client configurations,
## the answer (the first flight) of a real server of this package to the hello of a real client,
## with the two selector bytes in front. Run by `python3 -I tools/fuzz.py seeds`:
## `nim c -r fuzz/client_records_seeds.nim DIR`.

import std/os
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"

proc main() =
  if paramCount() != 1: quit "usage: client_records_seeds DIRECTORY"
  let dir = paramStr(1)
  createDir(dir)
  let ca = readFile(certs / "ca.pem")
  for sel in 0 ..< 8:
    let withCert = sel in {3, 6, 7}
    let cc = if withCert: tlsClientConfig(ca, readFile(certs / "client.pem"),
                                          readFile(certs / "client.key"))
             else: tlsClientConfig(ca)
    let sc = tlsServerConfig(readFile(certs / "server.pem"), readFile(certs / "server.key"),
                             clientCaPem = if withCert: ca else: "")
    for cfg in [cc, sc]:
      case sel
      of 0, 7: cfg.setVersions(tls13, tls13)
      of 1, 6: cfg.setVersions(tls12, tls12)
      of 4, 5: cfg.enableMlkem768()
      else: discard
    for alpn in [false, true]:
      let c = newClientTls(cc, "localhost", if alpn: @["h2"] else: @[])
      let s = newServerTls(sc, if alpn: @["h2"] else: @[])
      var hello = c.pullRecords()
      doAssert hello.len > 0, "the client has nothing to send"
      while hello.len > 0:
        let n = s.pushRecords(hello)
        if n == 0: break
        hello = hello[n .. ^1]
      let flight = s.pullRecords()
      doAssert flight.len > 0, "the server has nothing to answer"
      var seed = @[byte(sel + (if alpn: 8 else: 0)), 0'u8]
      seed.add flight
      writeFile(dir / ("flight-" & $sel & (if alpn: "-h2" else: "") & ".bin"), cast[string](seed))
      c.close()
      s.close()
  writeFile(dir / "empty", "")

main()
