## Wycheproof vectors (tests/wycheproof/, pinned in tests/wycheproof/LOCK) at the level of TLS: the
## key share of a ClientHello.
##
## The vectors of a key exchange (X25519: `public` is what the other side sends) are put into the
## key_share extension of a real TLS 1.3 ClientHello, and a server session reads it. Its answer is
## the ServerHello (the share was taken), a HelloRetryRequest, or an alert. The shared secret is
## not visible through this package's API, so what is checked is the decision, per flag of the
## vector (a decision per flag is recorded in `decisions`; a vector whose result is `acceptable`
## and has a flag with no decision fails the run, never a silent pass):
##
##  -- `valid` and everything that gives a shared secret that is not all zeros: the server answers
##     with a ServerHello (the share is taken and the handshake goes on);
##  -- a shared secret of all zeros (low-order points; RFC 7748 lets an implementation refuse them,
##     RFC 8446 says to abort the handshake with `illegal_parameter`): the server answers with the
##     alert 47, and says nothing else.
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

  test "X25519 (x25519_test.json)":
    let d = loadVectors("x25519_test.json")
    var t: Tally
    let zero = newSeq[byte](32)
    for g in d["testGroups"]:
      for v in g["tests"]:
        let id = $v["tcId"].getInt
        let flags = v["flags"].mapIt(it.getStr)
        let unknown = flags.filterIt(it notin knownFlags)
        if v["result"].getStr == "acceptable" and unknown.len > 0:
          t.failures.add id & ": no decision for the flags " & $unknown
          continue
        inc t.ran
        let shared = unhex(v["shared"].getStr)
        let got = serverAnswer(base.withKeyShare(0x1d, unhex(v["public"].getStr)))
        let expectRefused = shared == zero
        if expectRefused:
          if got == aAlert47: inc t.refused
          else:
            inc t.deviations
            t.failures.add id & " " & $flags & ": all-zero shared secret, the answer was " & $got
        else:
          if got == aServerHello: inc t.accepted
          else:
            inc t.deviations
            t.failures.add id & " " & $flags & ": the share should be taken, the answer was " & $got
    echo "  x25519: " & $t.ran & " ran, " & $t.accepted & " accepted, " & $t.refused &
               " refused as expected, " & $t.skipped & " skipped, " & $t.deviations & " deviations"
    for f in t.failures[0 ..< min(t.failures.len, 10)]: checkpoint f
    check t.failures.len == 0
    check t.ran == d["numberOfTests"].getInt
    check t.refused > 0 and t.accepted > 0
