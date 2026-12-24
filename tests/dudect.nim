## dudect: a statistical check that the time of a secret-dependent operation does not depend on the
## secret (Reparaz, Balasch, Verbauwhede, "Dude, is my code constant time?", 2016). Two classes of
## input are measured in random order; a Welch t-test on the two sets of timings says whether they
## differ. Here the secret is the private key of a server (EC P-256): class 0 is one fixed key
## (four configurations of it), class 1 four different keys of the same kind and size (EC P-256 and
## RSA 2048), and what is timed is the signing in
## the handshake: gtls.c (built here with -DGTLS_DUDECT) times the call of the signing function
## itself, so the length of the certificate of another key, which changes the rest of the flight,
## is not in the number. The same ClientHello is replayed in every measurement.
##
## Method as in dudect: the measurements are also cut at percentiles of their own distribution
## (the first 20 000 set the cuts) because the long tail of a noisy machine hides a small
## difference, and the largest |t| over the uncut and the cut sets is the result. |t| above 10 is a
## failure (dudect: "definitely leaking"); between 4.5 and 10 it is told in the report as suspicious
## and is not a failure of this run. The thresholds are the method's own, fixed before the first
## run; they are not to be raised to make a run pass.
##
## Two self-tests keep the tool honest: a compare that stops at the first difference (class 0
## differs in the first byte, class 1 in the last) must give |t| above 10, and a constant-time
## compare must not. A run that is cut short says how long it really ran.
##
## Usage: dudect [--seconds:N] [--selftest-seconds:N] [--junit:DIR]
##   nim c -d:release -o:build/dudect/dudect tests/dudect.nim && build/dudect/dudect --seconds:3600
##
## This takes hours at full length and is not run on a laptop: the workflow `dudect.yml` (GitHub
## Actions) runs it. A short run (a minute or two) only shows the harness works; its numbers say
## little.

# Before the import: Nim notes the C flags of gtls.c when it meets its {.compile.}.
{.passc: "-DGTLS_DUDECT".}
import std/[os, strutils, monotimes, times, random, math, algorithm, parseopt, sequtils]
import bearssl_tls

proc gtls_dudect_sign_ns(): clonglong {.importc, cdecl.}

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

proc dudectCert(key: string): string =
  ## The certificate this test signs with for a key (`tools/make_dudect_certs.py`): self-signed, and
  ## of one length for every key of a group. The time of the signing call depends on the length of
  ## the certificate (measured 2026-12-24: one key, certificates of 554 and 899 bytes, |t| 18.9; two
  ## keys, certificates of one length, |t| 1.5), so the two classes must not differ in it.
  pem("dudect/" & splitFile(key).name & ".pem")

# ----------------------------------------------------------------------------- statistics

type Welch = object
  n: array[2, int]
  mean, m2: array[2, float]

proc push(w: var Welch; c: int; x: float) =
  inc w.n[c]
  let d = x - w.mean[c]
  w.mean[c] += d / float(w.n[c])
  w.m2[c] += d * (x - w.mean[c])

proc tvalue(w: Welch): float =
  if w.n[0] < 2 or w.n[1] < 2: return 0
  let v0 = w.m2[0] / float(w.n[0] - 1)
  let v1 = w.m2[1] / float(w.n[1] - 1)
  let d = sqrt(v0 / float(w.n[0]) + v1 / float(w.n[1]))
  if d == 0: 0.0 else: (w.mean[0] - w.mean[1]) / d

const
  calibrate = 20_000          ## measurements that set the cuts
  cuts = 100                  ## as dudect: 1 - 0.5^(10 i / cuts)
  failAt = 10.0
  suspiciousAt = 4.5

type Tester = object
  first: seq[float]           ## the calibration measurements
  limits: seq[float]          ## cut values; empty until calibrated
  tests: seq[Welch]           ## [0] uncut, [1 ..] one for each cut
  count: int

proc init(): Tester = Tester(tests: newSeq[Welch](cuts + 1))

proc add(t: var Tester; c: int; x: float) =
  inc t.count
  if t.limits.len == 0:
    t.first.add x
    if t.first.len >= calibrate:
      var s = t.first
      s.sort()
      for i in 0 ..< cuts:
        let q = 1.0 - pow(0.5, 10.0 * float(i + 1) / float(cuts))
        t.limits.add s[min(int(q * float(s.len)), s.len - 1)]
    return                    # the calibration measurements are not tested (as in dudect)
  t.tests[0].push(c, x)
  for i in 0 ..< cuts:
    if x < t.limits[i]: t.tests[i + 1].push(c, x)

proc maxT(t: Tester): (float, int) =
  ## The largest |t| over the uncut set and the cut sets, and which one it is (0: uncut).
  for i in 0 ..< t.tests.len:
    let v = abs(t.tests[i].tvalue)
    if v > result[0]: result = (v, i)

# ----------------------------------------------------------------------------- scenarios

type Scenario = object
  name: string
  expectLeak: bool            ## a self-test that must be reported
  measure: proc (cls: int): float   ## nanoseconds

var sink {.volatile.}: int

proc leakyCompare(a, b: array[32, byte]): bool =
  for i in 0 ..< 32:
    if a[i] != b[i]: return false
  true

proc ctCompare(a, b: array[32, byte]): bool =
  var d = 0'u8
  for i in 0 ..< 32: d = d or (a[i] xor b[i])
  d == 0

var guessBuf: array[32, byte]     ## both classes are compared from this one place in memory

proc compareScenario(name: string; leaky: bool): Scenario =
  let secret = block:
    var a: array[32, byte]
    for i in 0 ..< 32: a[i] = byte(i * 7 + 3)
    a
  Scenario(name: name, expectLeak: leaky, measure: proc (cls: int): float =
    # The input is made at one fixed place, by the same instructions for both classes (the byte
    # that differs is chosen by an index, not by a branch), before the clock starts: only the
    # content differs, not its address or the code that made it (either shows a small difference of
    # time with tens of millions of measurements).
    guessBuf = secret
    let at = cls * 31
    guessBuf[at] = guessBuf[at] xor 1
    let t0 = getMonoTime()
    for _ in 0 ..< 200:
      sink += int(if leaky: leakyCompare(secret, guessBuf) else: ctCompare(secret, guessBuf))
    float((getMonoTime() - t0).inNanoseconds))

proc signScenario(name: string; version: TlsVersion; same: string; others: array[4, string]): Scenario =
  ## Server signing. Class 0: the same key (`same`: a file name under tests/certs without the
  ## extension), in four configurations of its own; class 1: four different keys of the same kind and
  ## size, one configuration each. Each class picks one of its four at random, so both classes touch
  ## four objects in memory in the same way and what differs is the key itself.
  for o in others:
    doAssert dudectCert(o).len == dudectCert(same).len,
      "the certificates of the two classes must be of one length: " & o & " and " & same
  var sameCfg, differ: seq[TlsConfig]
  for i in 0 ..< 4:
    let a = tlsServerConfig(dudectCert(same), pem(same & ".key"))
    a.setVersions(version, version)
    sameCfg.add a
    let b = tlsServerConfig(dudectCert(others[i]), pem(others[i] & ".key"))
    b.setVersions(version, version)
    differ.add b
  let cc = tlsClientConfig(pem"ca.pem")
  cc.setVersions(version, version)
  let hello = newClientTls(cc, "localhost", ["h2"]).pullRecords()
  var rng = initRand(0x5eed)
  Scenario(name: name, expectLeak: false, measure: proc (cls: int): float =
    let cfg = if cls == 0: sameCfg[rng.rand(3)] else: differ[rng.rand(3)]
    let s = newServerTls(cfg, ["h2"])
    discard s.pushRecords(hello)
    let r = s.pullRecords()
    doAssert r.len > 0, "the server sent nothing"
    s.close()
    float(gtls_dudect_sign_ns()))     # the time of the signing call, taken inside gtls.c

const
  ecOthers = ["server", "client", "ident/bob", "ident/carol"]
  rsaOthers = ["rsa2048/a", "rsa2048/b", "rsa2048/c", "rsa2048/d"]

# ----------------------------------------------------------------------------- the run

type Outcome = object
  name: string
  expectLeak: bool
  seconds: float
  samples: int
  maxT: float
  at: int
  failure: string
  note: string

proc run(sc: Scenario; seconds: int): Outcome =
  var tester = init()
  var rng = initRand(int(getMonoTime().ticks and 0x7fffffff))
  let start = getMonoTime()
  var lastReport = start
  while (getMonoTime() - start).inSeconds < seconds:
    let cls = rng.rand(1)
    tester.add(cls, sc.measure(cls))
    if tester.count mod 5000 == 0 and (getMonoTime() - lastReport).inSeconds >= 60:
      lastReport = getMonoTime()
      let (t, at) = tester.maxT
      echo "  ", sc.name, ": ", tester.count, " measurements, max |t| ", t.formatFloat(ffDecimal, 2),
           " (set ", at, ")"
  let (t, at) = tester.maxT
  result = Outcome(name: sc.name, expectLeak: sc.expectLeak,
                   seconds: float((getMonoTime() - start).inMilliseconds) / 1000.0,
                   samples: tester.count, maxT: t, at: at)
  if tester.limits.len == 0:
    result.failure = "too few measurements (" & $tester.count & ") to set the cuts: no result"
  elif sc.expectLeak:
    if t <= failAt: result.failure = "the self-test leak was NOT seen (max |t| " & $t & "): the tool is blind"
  elif t > failAt:
    result.failure = "leak: max |t| " & t.formatFloat(ffDecimal, 2) & " > " & $failAt & " (set " & $at & ")"
  elif t > suspiciousAt:
    result.note = "suspicious: max |t| above " & $suspiciousAt & " (not a failure of this run)"

proc esc(s: string): string =
  s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"))

proc writeJunit(dir: string; outcomes: seq[Outcome]) =
  createDir(dir)
  var x = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuites>\n"
  let failures = outcomes.countIt(it.failure.len > 0)
  x.add "<testsuite name=\"dudect\" tests=\"" & $outcomes.len & "\" failures=\"" & $failures & "\">\n"
  for o in outcomes:
    x.add "<testcase classname=\"dudect\" name=\"" & esc(o.name) & "\" time=\"" &
          o.seconds.formatFloat(ffDecimal, 1) & "\">\n"
    if o.failure.len > 0:
      x.add "<failure message=\"" & esc(o.failure) & "\">" & esc(o.failure) & "</failure>\n"
    x.add "<system-out>" & esc("ran " & o.seconds.formatFloat(ffDecimal, 1) & " s, " & $o.samples &
          " measurements, max |t| " & o.maxT.formatFloat(ffDecimal, 2) & " (set " & $o.at & ") " &
          o.note) & "</system-out>\n</testcase>\n"
  x.add "</testsuite>\n</testsuites>\n"
  writeFile(dir / "dudect.xml", x)

when isMainModule:
  var seconds = 60
  var selfSeconds = 20
  var junitDir = "build/junit/dudect"
  for kind, key, val in getopt():
    if kind == cmdLongOption:
      case key
      of "seconds": seconds = parseInt(val)
      of "selftest-seconds": selfSeconds = parseInt(val)
      of "junit": junitDir = val
      else: quit "unknown option --" & key
  var outcomes: seq[Outcome]
  for (sc, secs) in [(compareScenario("selftest-leaky-compare", true), selfSeconds),
                     (compareScenario("selftest-constant-time-compare", false), selfSeconds),
                     (signScenario("sign-ec-p256-tls13", tls13, "ident/alice", ecOthers), seconds),
                     (signScenario("sign-ec-p256-tls12", tls12, "ident/alice", ecOthers), seconds),
                     (signScenario("sign-rsa2048-tls13", tls13, "rsaserver", rsaOthers), seconds),
                     (signScenario("sign-rsa2048-tls12", tls12, "rsaserver", rsaOthers), seconds)]:
    echo "dudect ", sc.name, " for ", secs, " s"
    let o = run(sc, secs)
    echo "dudect ", sc.name, ": ", (if o.failure.len > 0: "FAILED: " & o.failure else: "ok"),
         " (ran ", o.seconds.formatFloat(ffDecimal, 1), " s, ", o.samples, " measurements, max |t| ",
         o.maxT.formatFloat(ffDecimal, 2), ")", (if o.note.len > 0: " " & o.note else: "")
    outcomes.add o
    writeJunit(junitDir, outcomes)   # after each, so a run that is cut leaves what it did
  let total = outcomes.foldl(a + b.seconds, 0.0)
  echo "dudect: ran ", total.formatFloat(ffDecimal, 1), " s in all"
  quit(if outcomes.anyIt(it.failure.len > 0): 1 else: 0)
