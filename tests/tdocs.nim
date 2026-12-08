## The documents say what the code does (docs/README.md says which checks are here): every
## exported name has a line in docs/api.md, every message of the code one in
## docs/troubleshooting.md, every page of docs/ is in docs/README.md, and every relative link of the
## Markdown files points to a file.

import ./junit
import std/[unittest, os, strutils, re]

const root = currentSourcePath.parentDir.parentDir

proc inBackticks(doc, name: string): bool =
  ## `name` appears as a word inside a `...` span of `doc`.
  doc.contains(re("`[^`\\n]*\\b" & name & "\\b[^`\\n]*`"))

proc exportedNames(file: string): seq[string] =
  ## Names marked with `*`: procs, types, constants, fields.
  for line in lines(root / file):
    var m: array[1, string]
    if line.match(re"^\s*(?:proc|func|template|iterator|macro)\s+`?([A-Za-z0-9_]+)`?\*", m) or
       line.match(re"^\s*([A-Za-z][A-Za-z0-9_]*)\*\s*[:=]", m) or
       line.match(re"^\s*([A-Za-z][A-Za-z0-9_]*)\*\s*\{", m):
      if m[0] notin result: result.add m[0]

proc literalPrefix(lit: string): string =
  ## The fixed part of a message: up to a printf conversion, without trailing blanks.
  let i = lit.find('%')
  (if i >= 0: lit[0 ..< i] else: lit).strip(leading = false)

proc codeMessages(): seq[string] =
  ## gtls.c: what goes into g_err. bearssl_tls.nim: the first literal of each TlsError, and the
  ## literals that are reasons of a failed session ("TLS...", "peer ...").
  var found: seq[string]
  for line in lines(root / "src/bearssl_tls/gtls.c"):
    var m: array[1, string]
    if line.find(re"(?:strcpy\(g_err,|snprintf\(g_err, sizeof g_err,)\s*""([^""]+)""", m) >= 0:
      found.add literalPrefix(m[0])
  for line in lines(root / "src/bearssl_tls.nim"):
    var m: array[1, string]
    if line.find(re"newException\(TlsError,\s*""([^""]+)""", m) >= 0:
      found.add literalPrefix(m[0])
    for lit in line.findAll(re("\"(?:TLS|peer )[^\"]*\"")):
      found.add literalPrefix(lit[1 .. ^2])
  for msg in found:
    if msg.len > 0 and msg notin result:
      result.add msg

proc markdownFiles(): seq[string] =
  for f in walkDirRec(root, relative = true):
    if f.endsWith(".md") and not f.startsWith("build") and not f.startsWith("nimcache") and
       not f.startsWith(".git"):
      result.add f

suite "the documents":
  test "every exported name has a line in docs/api.md":
    let api = readFile(root / "docs/api.md")
    for f in ["src/bearssl_tls.nim", "src/bearssl_tls/peerid.nim"]:
      for name in exportedNames(f):
        checkpoint f & ": " & name
        check api.inBackticks(name)

  test "every message of the code has a line in docs/troubleshooting.md":
    let doc = readFile(root / "docs/troubleshooting.md")
    let msgs = codeMessages()
    checkpoint "messages found in the code: " & $msgs.len & ": " & msgs.join(" | ")
    check msgs.len >= 25          # the reader of the code still finds them
    for msg in msgs:
      checkpoint msg
      check msg in doc

  test "every page of docs/ is in docs/README.md":
    let index = readFile(root / "docs/README.md")
    for f in walkDirRec(root / "docs", relative = true):
      if f.endsWith(".md") and f != "README.md":
        checkpoint f
        check ("(" & f & ")") in index

  test "every relative link of the documents points to a file":
    var n = 0
    for f in markdownFiles():
      # links in prose only: a fenced code block holds code such as `cast[string](got)`
      let text = readFile(root / f).replace(re"(?s)```.*?```", "")
      for link in text.findAll(re"\]\(([^)\s]+)\)"):
        var target = link[2 .. ^2]
        if target.startsWith("http://") or target.startsWith("https://") or
           target.startsWith("mailto:") or target.startsWith("#"):
          continue
        let hash = target.find('#')
        if hash >= 0: target = target[0 ..< hash]
        inc n
        checkpoint f & " -> " & target
        check fileExists(root / f.parentDir / target) or dirExists(root / f.parentDir / target)
    check n > 50
