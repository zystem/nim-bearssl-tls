## Writes the seed corpus of fuzz/server_records.nim: the first flight (the ClientHello) that a real
## client of this package sends to each of its eight server configurations, with the two selector
## bytes in front. Run by `python3 -I tools/fuzz.py seeds`: `nim c -r fuzz/server_records_seeds.nim DIR`.

import std/os
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"

proc main() =
  if paramCount() != 1: quit "usage: server_records_seeds DIRECTORY"
  let dir = paramStr(1)
  createDir(dir)
  let ca = readFile(certs / "ca.pem")
  for sel in 0 ..< 8:
    let cfg = tlsClientConfig(ca, readFile(certs / "client.pem"), readFile(certs / "client.key"))
    case sel
    of 0, 2: cfg.setVersions(tls13, tls13)
    of 1, 3: cfg.setVersions(tls12, tls12)
    of 6, 7: cfg.enableMlkem768()
    else: discard
    for alpn in [false, true]:
      let c = newClientTls(cfg, "localhost", if alpn: @["h2"] else: @[])
      let flight = c.pullRecords()
      doAssert flight.len > 0, "the client has nothing to send"
      var seed = @[byte(sel + (if alpn: 8 else: 0)), 0'u8]
      seed.add flight
      writeFile(dir / ("hello-" & $sel & (if alpn: "-h2" else: "") & ".bin"), cast[string](seed))
      c.close()
  writeFile(dir / "empty", "")

main()
