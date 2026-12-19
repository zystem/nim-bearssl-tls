version       = "0.3.20"
author        = "zystem"
description   = "I/O-free TLS 1.3 and 1.2 client and server on BearSSL (the zystem/BearSSL fork)"
license       = "MIT"
srcDir        = "src"
installExt    = @["nim", "c"]

# nim-bearssl with TLS 1.3: the fork zystem/nim-bearssl 0.3.1.4 (BearSSL v0.6.1-tls13.4), pinned.
requires "nim >= 2.2.12",
         "https://github.com/zystem/nim-bearssl#ce8ff94f2482322ea9ca684f1d456af994ea67bb"

# chronos is for the example of docs/guides/chronos.md and its test only: a program that uses this
# package does not get it. The tasks that build the example ask for it (a nimble that is too old
# for `taskRequires`, the one of Nim 2.2.12, ignores this: `tools/ci/chronos-deps` and ci.yml install chronos for it).
for task in ["test", "asan", "lint", "coverage"]:
  taskRequires task, "https://github.com/status-im/nim-chronos#4df99a511ad12ee90fe758004c22d9e6fac83e60"   # v4.6.0

from std/os import splitFile
from std/strutils import join

const tests = ["tests/tengine.nim", "tests/tpeerid.nim", "tests/tmemory.nim",
               "tests/tcryptoimpl.nim", "tests/tgroup.nim", "tests/tidentity.nim", "tests/toptcert.nim", "tests/tmultimsg.nim", "tests/twipe.nim", "tests/texample.nim",
               "tests/tversion.nim", "tests/tdocs.nim", "tests/twycheproof.nim"]

proc runAll(flags, tag: string; allowSkip = "") =
  # A nimcache per flag set and program: Nim reuses a C object built with other flags (tmemory and
  # tcryptoimpl build gtls.c with their own -D), so no two programs share one. Each program
  # writes build/junit/<tag>/<name>.xml; tools/check_junit.py reads them with an XML parser and
  # fails on a failed test, and on a file that is missing or not closed.
  let dir = "build/junit/" & tag
  rmDir(dir)
  mkDir(dir)
  putEnv("BEARSSL_TLS_JUNIT", dir)
  var names: seq[string]
  var failed = 0
  for t in tests:
    let (_, name, _) = splitFile(t)
    names.add name
    try:
      exec "nim c -r --hints:off --nimcache:nimcache/" & tag & "/" & name & " " & flags & " " &
           getEnv("BEARSSL_TLS_FLAGS") & " " & t
    except OSError:
      inc failed               # the XML check below says which, and the task fails
  let allow = if allowSkip.len > 0: "--allow-skip=" & allowSkip & " " else: ""
  exec "python3 tools/check_junit.py " & allow & dir & " " & names.join(" ")
  if failed > 0: quit $failed & " test program(s) failed"

task test, "Run the tests, as they are and under -std=c99":
  runAll("", "plain")
  # A strict -std=c99 on every C file, as the yyjson package puts there with {.passC.}: gtls.c
  # must declare what it uses from POSIX itself (strdup cut to an int crashed in addTrustedCa).
  runAll("--passC:-std=c99", "c99")

task asan, "Run the tests under AddressSanitizer, UndefinedBehaviorSanitizer and LeakSanitizer":
  runAll("-d:useMalloc --debugger:native " &
         "--passC:-fsanitize=address,undefined --passL:-fsanitize=address,undefined " &
         "--passC:-fno-sanitize-recover=undefined", "asan",
         # twipe wraps `free`, which the sanitizer owns under -d:useMalloc: it runs in `test`
         allowSkip = "twipe")

task lint, "Style (NEP-1) and warnings: nothing may be reported":
  var files = @["src/bearssl_tls.nim", "src/bearssl_tls/peerid.nim", "examples/inmemory.nim",
                "examples/socket.nim", "examples/chronostls.nim", "fuzz/peer_cert.nim",
                "fuzz/server_records.nim", "fuzz/server_records_seeds.nim",
                "fuzz/client_records.nim", "fuzz/client_records_seeds.nim",
                "tests/timecop.nim", "tests/dudect.nim", "tests/tlsfuzzer_server.nim"]
  for t in tests: files.add t
  var bad = 0
  for f in files:
    let (output, code) = gorgeEx("nim check --hints:off --warnings:on --styleCheck:error " &
      getEnv("BEARSSL_TLS_FLAGS") & " " & f)
    if code != 0 or "Warning:" in output:
      echo "FAILED: ", f, "\n", output
      inc bad
  if bad > 0: quit "lint: " & $bad & " file(s) fail"
  echo "lint: ", files.len, " files clean"

task coverage, "Statement coverage of the library by the tests (fails under 80%)":
  # tools/coverage.py builds every test program with gcov, runs it and counts the lines of
  # src/bearssl_tls.nim, src/bearssl_tls/peerid.nim and src/bearssl_tls/gtls.c.
  exec "python3 -I tools/coverage.py"
