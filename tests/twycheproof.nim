## Wycheproof vectors (tests/wycheproof/, pinned in tests/wycheproof/LOCK) at the level of TLS: the
## key share of a ClientHello.
##
## The vectors of a key exchange (X25519, ECDH on P-256, P-384 and P-521: `public` is what the other
## side sends) are put into the key_share extension of a real TLS 1.3 ClientHello, and a server
## session reads it. Its answer is the ServerHello (the share was taken), a HelloRetryRequest, or an
## alert. The shared secret is not visible through this package's API, so what is checked is the
## decision:
##
##  -- X25519: a share that gives a shared secret that is not all zeros is taken (a ServerHello); a
##     shared secret of all zeros (low-order points; RFC 7748 lets an implementation refuse them,
##     RFC 8446 says to abort the handshake) gets the alert 47 (`illegal_parameter`);
##  -- ECDH: a `valid` point is taken; an `invalid` one (a point that is not on the curve, a point of
##     another curve, a wrong encoding) and an `acceptable` one (a compressed point, which TLS 1.3
##     does not allow in a key share) get the alert 47.
##
## A vector whose result is `acceptable` and has a flag with no decision fails the run (the
## decisions are in `ecdhAcceptable` and `knownFlags`), never a silent pass.
##
## Each test prints how many vectors ran, were accepted, were refused as expected, were skipped
## (with the reasons), and how many deviated. A deviation is a failure.

import ./junit
import std/[unittest, json, os, strutils, tables, sequtils]
import bearssl_tls
import bearssl/abi/bearssl_hash

const dir = currentSourcePath.parentDir / "wycheproof"
const certs = currentSourcePath.parentDir / "certs"
const hrrRandom = "cf21ad74e59a6111be1d8c021e65b891c2a211167abb8c5e079e09e2c8a8339c"

proc unhex(s: string): seq[byte] =
  for i in 0 ..< s.len div 2: result.add byte(parseHexInt(s[2 * i ..< 2 * i + 2]))

proc u16(h: openArray[byte]; at: int): int = int(h[at]) shl 8 or int(h[at + 1])

proc clientHello(cfg: TlsConfig): seq[byte] =
  newClientTls(cfg, "localhost", ["h2"]).pullRecords()

proc withKeyShare(h: seq[byte]; group: int; key: seq[byte]): seq[byte] =
  ## The ClientHello `h` with its key_share extension replaced by one entry (`group`, `key`); the
  ## lengths of the extension, the list of extensions, the handshake message and the record follow.
  var p = 5 + 4 + 2 + 32                    # record header, handshake header, version, random
  p += 1 + int(h[p])                        # session id
  p += 2 + u16(h, p)                        # cipher suites
  p += 1 + int(h[p])                        # compression methods
  let extLenAt = p
  var q = p + 2
  let extEnd = q + u16(h, p)
  var exts: seq[byte]
  var replaced = false
  while q < extEnd:
    let t = u16(h, q)
    let l = u16(h, q + 2)
    if t == 0x33:
      let entry = @[byte(group shr 8), byte(group and 255), byte(key.len shr 8), byte(key.len and 255)] & key
      let body = @[byte(entry.len shr 8), byte(entry.len and 255)] & entry
      exts.add [0x00'u8, 0x33, byte(body.len shr 8), byte(body.len and 255)]
      exts.add body
      replaced = true
    else:
      exts.add h[q ..< q + 4 + l]
    q += 4 + l
  doAssert replaced, "the ClientHello has no key_share extension"
  result = h[0 ..< extLenAt]
  result.add [byte(exts.len shr 8), byte(exts.len and 255)]
  result.add exts
  let hs = result.len - 9
  result[3] = byte((result.len - 5) shr 8); result[4] = byte((result.len - 5) and 255)
  result[6] = byte(hs shr 16); result[7] = byte(hs shr 8); result[8] = byte(hs and 255)

type Answer = enum aServerHello, aHelloRetry, aAlert47, aOtherAlert, aNothing, aOther

proc answer(server: TlsConn): Answer =
  let r = server.pullRecords()
  if r.len < 6: return aNothing
  if r[0] == 0x15: return (if r.len >= 7 and r[6] == 47: aAlert47 else: aOtherAlert)
  if r[0] == 0x16 and r[5] == 2 and r.len >= 43:
    var rnd = ""
    for b in r[11 ..< 43]: rnd.add toHex(int(b), 2).toLowerAscii
    return if rnd == hrrRandom: aHelloRetry else: aServerHello
  aOther

type Tally = object
  ran, accepted, refused, skipped, deviations: int
  skipReasons: CountTable[string]
  failures: seq[string]

const knownFlags = ["Normal", "Ktv", "EdgeCaseMultiplication", "EdgeCasePrivateKey",
  "EdgeCaseShared", "SpecialPublicKey", "Twist", "SmallPublicKey", "LowOrderPublic",
  "NonCanonicalPublic", "ZeroSharedSecret"]

# Decisions: the server takes the share of every flag but the all-zero shared secret, which it
# refuses with the alert 47 (checked below by the vector's own `shared`, not by the flag alone).
# A flag that is not in this list is new in the vectors: the run fails and a decision is made.
# ECDH: `acceptable` has one kind of vector, a compressed point (flags CompressedPublic and
# CompressedPoint); TLS 1.3 allows only uncompressed points in a key share (RFC 8446, 4.2.8.2), so
# the decision is to refuse it. Every other flag of an ECDH file is `valid` or `invalid`.
const ecdhAcceptable = ["CompressedPublic", "CompressedPoint"]

proc sha256Hex(s: string): string =
  var ctx: Sha256Context
  sha256Init(ctx)
  if s.len > 0: sha256Update(ctx, s[0].unsafeAddr, csize_t(s.len))
  var h: array[32, byte]
  sha256Out(ctx, h[0].addr)
  for b in h: result.add toHex(int(b), 2).toLowerAscii

proc loadVectors(name: string): JsonNode =
  ## Reads a vector file only if its SHA-256 is the one in LOCK.
  var want = ""
  for line in readFile(dir / "LOCK").splitLines:
    let parts = line.splitWhitespace
    if parts.len == 3 and parts[0] == "sha256" and parts[2] == name: want = parts[1]
  doAssert want.len == 64, name & " has no hash in tests/wycheproof/LOCK"
  let text = readFile(dir / name)
  doAssert sha256Hex(text) == want, name & " is not the file that LOCK pins"
  parseJson(text)

suite "Wycheproof at the level of TLS: the key share of a ClientHello":
  let ca = readFile(certs / "ca.pem")
  let cc = tlsClientConfig(ca)
  let sc = tlsServerConfig(readFile(certs / "server.pem"), readFile(certs / "server.key"))
  cc.setVersions(tls13, tls13)
  sc.setVersions(tls13, tls13)
  let base = clientHello(cc)

  proc serverAnswer(hello: seq[byte]): Answer =
    let s = newServerTls(sc, ["h2"])
    discard s.pushRecords(hello)
    result = s.answer()
    s.close()

  test "control: the unchanged ClientHello gets a ServerHello; a share of zeros gets the alert 47":
    check serverAnswer(base) == aServerHello
    check serverAnswer(base.withKeyShare(0x1d, newSeq[byte](32))) == aAlert47
    check serverAnswer(base.withKeyShare(0x1d, @[byte 1, 2, 3])) != aServerHello  # a short share

  proc runFile(file: string; group: int; ecdh: bool) =
    ## One vector file: every vector goes into the key_share as `group` and the answer is judged.
    let d = loadVectors(file)
    var t: Tally
    let zero = newSeq[byte](32)
    for g in d["testGroups"]:
      for v in g["tests"]:
        let id = $v["tcId"].getInt
        let flags = v["flags"].mapIt(it.getStr)
        let verdict = v["result"].getStr
        if verdict == "acceptable" and ecdh and not flags.allIt(it in ecdhAcceptable):
          t.failures.add id & ": no decision for the flags " & $flags
          continue
        if verdict == "acceptable" and not ecdh and flags.anyIt(it notin knownFlags):
          t.failures.add id & ": no decision for the flags " & $flags
          continue
        inc t.ran
        let got = serverAnswer(base.withKeyShare(group, unhex(v["public"].getStr)))
        # What the server must do: refuse (the alert 47) or take the share (a ServerHello).
        # X25519: refuse exactly when the shared secret is all zeros. ECDH: refuse `invalid`
        # vectors (a point not on the curve, of another curve, a wrong encoding) and the
        # `acceptable` ones, which are compressed points that TLS 1.3 forbids (RFC 8446, 4.2.8.2);
        # take `valid` ones.
        let expectRefused =
          if ecdh: verdict != "valid"
          else: unhex(v["shared"].getStr) == zero
        if expectRefused:
          if got == aAlert47: inc t.refused
          else:
            inc t.deviations
            t.failures.add id & " " & $flags & ": should be refused with the alert 47, the answer was " & $got
        else:
          if got == aServerHello: inc t.accepted
          else:
            inc t.deviations
            t.failures.add id & " " & $flags & ": the share should be taken, the answer was " & $got
    echo "  " & file & ": " & $t.ran & " ran, " & $t.accepted & " accepted, " & $t.refused &
         " refused as expected, " & $t.skipped & " skipped, " & $t.deviations & " deviations"
    for f in t.failures[0 ..< min(t.failures.len, 10)]: checkpoint f
    check t.failures.len == 0
    check t.ran == d["numberOfTests"].getInt
    check t.accepted > 0 and t.refused > 0

  test "X25519 (x25519_test.json)":
    runFile("x25519_test.json", 0x1d, ecdh = false)

  test "ECDH P-256 (ecdh_secp256r1_ecpoint_test.json)":
    runFile("ecdh_secp256r1_ecpoint_test.json", 0x17, ecdh = true)

  test "ECDH P-384 (ecdh_secp384r1_ecpoint_test.json)":
    runFile("ecdh_secp384r1_ecpoint_test.json", 0x18, ecdh = true)

  test "ECDH P-521 (ecdh_secp521r1_ecpoint_test.json)":
    runFile("ecdh_secp521r1_ecpoint_test.json", 0x19, ecdh = true)
