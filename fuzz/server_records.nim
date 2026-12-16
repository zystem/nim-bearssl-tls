## Fuzz target: a TLS server session fed with the bytes a stranger sends (`pushRecords`).
##
## libFuzzer calls `LLVMFuzzerTestOneInput`. The first byte picks one of eight server configurations
## (TLS 1.3 only, TLS 1.2 only, both; with a required client certificate, with one that may be left
## out; with the hybrid key exchange, required or not; ALPN or not), the second the size of the
## pieces the rest is handed over in (0: all at once), the rest is the stream of records. What is
## checked does not depend on the input: nothing crashes (AddressSanitizer, UBSan, LeakSanitizer
## stop the run), every loop ends, the engine never takes more than it was given, a closed
## connection takes nothing, a session that is not verified sends and gives no plaintext, a failed
## peer stays failed, and nothing but `TlsError` comes out of the calls.
##
## Build and run: `python3 -I tools/fuzz.py build server_records` and `... run server_records
## --seconds 60` (docs/fuzzing.md). The seed corpus (`fuzz/corpus/server_records/`) is the first
## flight of a real client of each configuration: `python3 -I tools/fuzz.py seeds`.
##
## Said plainly: the target reaches what a plaintext ClientHello reaches and what the server does
## with a flight that does not fit. It cannot reach the encrypted part of a TLS 1.3 handshake or
## the Finished messages of TLS 1.2 by itself, because the bytes are not signed by keys of this
## session; the records of a handshake made by two sessions are what `tests/tfuzz.nim` changes.

import std/os
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"
const
  caPem = staticRead(certs / "ca.pem")
  serverPem = staticRead(certs / "server.pem")
  serverKey = staticRead(certs / "server.key")

proc NimMain() {.importc: "NimMain", cdecl.}

proc scene(n: int): TlsConfig =
  ## The configuration of selector `n` (0 ..< 8).
  result = tlsServerConfig(serverPem, serverKey, clientCaPem = if n in {2, 3, 5}: caPem else: "")
  case n
  of 0, 2: result.setVersions(tls13, tls13)
  of 1, 3: result.setVersions(tls12, tls12)
  of 5: result.allowNoClientCert()
  of 6: result.enableMlkem768()
  of 7: result.requireHybridGroup()
  else: discard

var configs: array[8, TlsConfig]

proc LLVMFuzzerInitialize(argc: ptr cint; argv: ptr ptr cstring): cint {.exportc, cdecl.} =
  NimMain()               # the runtime, because libFuzzer owns `main`
  for i in 0 ..< configs.len: configs[i] = scene(i)
  0

proc drive(sel, piece: int; stream: openArray[byte]) =
  let t = newServerTls(configs[sel and 7], if (sel and 8) != 0: @["h2"] else: @[])
  var off = 0
  var stalls = 0
  while off < stream.len and stalls < 4:
    let size = if piece == 0: stream.len else: piece
    let chunk = stream[off ..< min(off + size, stream.len)]
    let wasClosed = t.isClosed
    let n = t.pushRecords(chunk)
    doAssert n >= 0 and n <= chunk.len, "pushRecords took more than it was given"
    if wasClosed: doAssert n == 0, "a closed connection took bytes"
    # a program takes what the engine has to say before it gives more
    let outBytes = t.pullRecords()
    if n == 0 and outBytes.len == 0: inc stalls else: stalls = 0
    off += n
  var failed = false
  try: t.checkPeer()
  except TlsError: failed = true
  if failed:
    var again = false
    try: t.checkPeer()
    except TlsError: again = true
    doAssert again, "a failed peer was verified when asked again"
  var got: seq[byte]
  try: t.pullApp(got)
  except TlsError: doAssert failed, "pullApp raised for a peer that had not failed"
  doAssert got.len == 0, "plaintext came out of a session whose peer made no valid handshake"
  if not t.handshakeDone or failed:
    doAssert t.pushApp(@[1'u8, 2, 3]) == 0, "plaintext was queued for a peer that is not verified"
  discard t.errorMessage
  discard t.peerCert()
  t.close()
  discard t.pullRecords()
  # `close` only sends close_notify: BearSSL then waits for the peer's, so the connection may still
  # take bytes until `isClosed`; a closed one takes none
  let wasClosed = t.isClosed
  let more = t.pushRecords(@[21'u8, 3, 3, 0, 2, 1, 0])
  if wasClosed: doAssert more == 0, "a closed connection took bytes"

proc LLVMFuzzerTestOneInput(data: ptr UncheckedArray[byte]; size: csize_t): cint
    {.exportc, cdecl.} =
  if size >= 2:
    var s = newSeq[byte](int(size) - 2)
    if s.len > 0: copyMem(addr s[0], addr data[2], s.len)
    drive(int(data[0]) and 15, int(data[1]), s)
  0
