## Fuzz target: a TLS client session fed with the bytes a stranger sends as a server (`pushRecords`).
##
## libFuzzer calls `LLVMFuzzerTestOneInput`. The first byte picks one of eight client configurations
## (bits 0-2: TLS 1.3 only, TLS 1.2 only, both, both with a client certificate, hybrid key exchange
## on or required, TLS 1.2 or 1.3 with a client certificate), bit 3 an ALPN offer, bit 4 a server name
## that is not the one in the certificate; the second byte is the size of the pieces the rest is
## handed over in (0: all at once), the rest is the stream of records. The client sends its hello
## first, as a program's client does. What is checked does not depend on the input: nothing
## crashes (AddressSanitizer, UBSan, LeakSanitizer stop the run), every loop ends, the engine never
## takes more than it is given, a closed connection takes nothing, a failed peer stays failed, no
## plaintext comes out of or goes into a session that is not verified, only `TlsError` comes out
## of the calls, and, the one that matters most: **the handshake never finishes**. The bytes are not
## the answer of a server that holds the key of a certificate our CA signed, so a client that
## finished it would have accepted a server it could not know (a broken check of the chain, the
## name or the signature).
##
## Build and run: `python3 -I tools/fuzz.py build client_records` and `... run client_records
## --seconds 60` (docs/fuzzing.md). The seed corpus (`fuzz/corpus/client_records/`) is the answer of
## a real server to a real client, for each configuration: `python3 -I tools/fuzz.py seeds`.
##
## Said plainly: TLS 1.2 is plaintext up to ChangeCipherSpec, so the ServerHello, the Certificate
## (the X.509 reader and the chain check) and the key exchange are reached; in TLS 1.3 only the
## ServerHello is, the rest is encrypted and a changed byte fails the tag. The server's signature
## over our random cannot be right, so the last steps of a TLS 1.2 handshake are not reached.

import std/os
import bearssl_tls

const certs = currentSourcePath.parentDir.parentDir / "tests" / "certs"
const
  caPem = staticRead(certs / "ca.pem")
  clientPem = staticRead(certs / "client.pem")
  clientKey = staticRead(certs / "client.key")

proc NimMain() {.importc: "NimMain", cdecl.}

proc scene(n: int): TlsConfig =
  ## The configuration of selector `n` (0 ..< 8).
  result =
    if n in {3, 6, 7}: tlsClientConfig(caPem, clientPem, clientKey)
    else: tlsClientConfig(caPem)
  case n
  of 0, 7: result.setVersions(tls13, tls13)
  of 1, 6: result.setVersions(tls12, tls12)
  of 4: result.enableMlkem768()
  of 5: result.requireHybridGroup()
  else: discard

var configs: array[8, TlsConfig]

proc LLVMFuzzerInitialize(argc: ptr cint; argv: ptr ptr cstring): cint {.exportc, cdecl.} =
  NimMain()               # the runtime, because libFuzzer owns `main`
  for i in 0 ..< configs.len: configs[i] = scene(i)
  0

proc drive(sel, piece: int; stream: openArray[byte]) =
  let name = if (sel and 16) != 0: "other.example" else: "localhost"
  let t = newClientTls(configs[sel and 7], name, if (sel and 8) != 0: @["h2"] else: @[])
  discard t.pullRecords()                  # our hello goes out first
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
  doAssert not t.handshakeDone, "the handshake finished with bytes no server of ours made"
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
    drive(int(data[0]) and 31, int(data[1]), s)
  0
