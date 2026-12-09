## The documents say what the code does (docs/README.md says which checks are here): every
## exported name has a line in docs/api.md, every message of the code one in
## docs/troubleshooting.md, every page of docs/ is in docs/README.md, and every relative link of the
## Markdown files points to a file.
##
## No regular expressions: std/re loads libpcre at run time, which a machine need not have (the
## Ubuntu 24.04 runner has none). The small scanners below do the same work with strutils.

import ./junit
import std/[unittest, os, strutils]

const root = currentSourcePath.parentDir.parentDir
const identChars = {'A'..'Z', 'a'..'z', '0'..'9', '_'}

proc hasWord(s, word: string): bool =
  ## `word` appears in `s` with no identifier character on either side.
  var i = s.find(word)
  while i >= 0:
    let before = i == 0 or s[i - 1] notin identChars
    let after = i + word.len >= s.len or s[i + word.len] notin identChars
    if before and after: return true
    i = s.find(word, i + 1)

proc inBackticks(doc, name: string): bool =
  ## `name` appears as a word inside a `...` span of `doc` (a span does not cross a line).
  for line in doc.splitLines:
    let parts = line.split('`')
    for k in countup(1, parts.len - 2, 2):   # odd parts lie between two backticks
      if parts[k].hasWord(name): return true

proc identAt(s: string, i: int): string =
  var j = i
  while j < s.len and s[j] in identChars: inc j
  s[i ..< j]

proc exportedName(line: string): string =
  ## The name a line exports with `*` (a proc, a type, a constant, a field), or "".
  var s = line.strip(trailing = false)
  for kw in ["proc", "func", "template", "iterator", "macro"]:
    if s.startsWith(kw & " "):
      s = s[kw.len .. ^1].strip(trailing = false)
      let quoted = s.startsWith("`")
      let name = s.identAt(ord(quoted))
      let rest = ord(quoted) + name.len + ord(quoted)
      if name.len > 0 and rest < s.len and s[rest] == '*': return name
      return ""
  if s.len == 0 or s[0] notin {'A'..'Z', 'a'..'z'}: return ""
  let name = s.identAt(0)
  if name.len >= s.len or s[name.len] != '*': return ""
  let rest = s[name.len + 1 .. ^1].strip(trailing = false)
  if rest.len > 0 and rest[0] in {':', '=', '{'}: name else: ""

proc exportedNames(file: string): seq[string] =
  for line in lines(root / file):
    let name = exportedName(line)
    if name.len > 0 and name notin result: result.add name

proc literalAfter(line, opener: string): string =
  ## The string literal that follows `opener` (after blanks), or "".
  let i = line.find(opener)
  if i < 0: return ""
  let rest = line[i + opener.len .. ^1].strip(trailing = false)
  if not rest.startsWith("\""): return ""
  let close = rest.find('"', 1)
  if close <= 1: "" else: rest[1 ..< close]

proc reasonLiterals(line: string): seq[string] =
  ## Literals that begin with "TLS" or "peer ", scanned left to right without overlap.
  var i = line.find('"')
  while i >= 0 and i + 1 < line.len:
    let body = line[i + 1 .. ^1]
    let close = line.find('"', i + 1)
    if close < 0: break
    if body.startsWith("TLS") or body.startsWith("peer "):
      result.add line[i + 1 ..< close]
      i = line.find('"', close + 1)
    else:
      i = close

proc literalPrefix(lit: string): string =
  ## The fixed part of a message: up to a printf conversion, without trailing blanks.
  let i = lit.find('%')
  (if i >= 0: lit[0 ..< i] else: lit).strip(leading = false)

proc codeMessages(): seq[string] =
  ## gtls.c: what goes into g_err. bearssl_tls.nim: the first literal of each TlsError, and the
  ## literals that are reasons of a failed session ("TLS...", "peer ...").
  var found: seq[string]
  for line in lines(root / "src/bearssl_tls/gtls.c"):
    for opener in ["strcpy(g_err,", "snprintf(g_err, sizeof g_err,"]:
      found.add literalPrefix(line.literalAfter(opener))
  for line in lines(root / "src/bearssl_tls.nim"):
    found.add literalPrefix(line.literalAfter("newException(TlsError,"))
    for lit in reasonLiterals(line):
      found.add literalPrefix(lit)
  for msg in found:
    if msg.len > 0 and msg notin result:
      result.add msg

proc withoutFences(text: string): string =
  ## The text outside ``` fences: a fenced block holds code such as `cast[string](got)`.
  let parts = text.split("```")
  for k in countup(0, parts.high, 2): result.add parts[k]

proc relativeLinks(text: string): seq[string] =
  ## The targets of the Markdown links `](target)`: no blank inside, closed by `)`.
  var i = text.find("](")
  while i >= 0:
    var j = i + 2
    while j < text.len and text[j] notin {')', ' ', '\t', '\n', '\r'}: inc j
    if j > i + 2 and j < text.len and text[j] == ')':
      result.add text[i + 2 ..< j]
    i = text.find("](", i + 2)

proc isOurDocument(rel: string): bool =
  ## A Markdown file of this repository, not of what a build or a tool put in the tree: build
  ## output, nimcache, and hidden directories other than .github (the CI's setup-nim unpacks Nim,
  ## with its own documents, into .nim_runtime).
  if not rel.endsWith(".md"): return false
  let dirs = rel.split(DirSep)[0 ..< ^1]
  if dirs.len > 0 and dirs[0] in ["build", "nimcache"]: return false
  for d in dirs:
    if d.startsWith(".") and d != ".github": return false
  true

proc markdownFiles(): seq[string] =
  for f in walkDirRec(root, relative = true):
    if f.isOurDocument: result.add f

suite "the scanners":
  test "they read what they must and nothing else":
    check exportedName("proc newTlsConfig*(): TlsConfig =") == "newTlsConfig"
    check exportedName("  proc `==`*(a, b: X): bool") == ""
    check exportedName("func `alpn`*(t: TlsConn): string") == "alpn"
    check exportedName("proc inner(x: int) =") == ""
    check exportedName("  subject*: string") == "subject"
    check exportedName("  TlsConn* = ref object") == "TlsConn"
    check exportedName("  CipherOrder* {.pure.} = enum") == "CipherOrder"
    check exportedName("  x * y: int") == ""
    check "`foo(bar)` and".inBackticks("bar")
    check not "`foobar` and".inBackticks("bar")
    check not "bar `x`".inBackticks("bar")
    check not "`a\nbar`".inBackticks("bar")
    check "x(strcpy(g_err, \"no key\"));".literalAfter("strcpy(g_err,") == "no key"
    check reasonLiterals("""f("TLS a", "x", "peer b") & "peer" """) == @["TLS a", "peer b"]
    check literalPrefix("bad size %d ") == "bad size"
    check withoutFences("a```x](y)```b") == "ab"
    check relativeLinks("[a](b.md) [c](d e) [f](g#h)") == @["b.md", "g#h"]
    check "README.md".isOurDocument and ("docs" / "api.md").isOurDocument
    check (".github" / "PULL_REQUEST_TEMPLATE.md").isOurDocument
    check not (".nim_runtime" / "doc" / "x.md").isOurDocument
    check not ("build" / "x.md").isOurDocument and not ("nimcache" / "x.md").isOurDocument
    check not ("docs" / "api.txt").isOurDocument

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
      for link in readFile(root / f).withoutFences.relativeLinks:
        var target = link
        if target.startsWith("http://") or target.startsWith("https://") or
           target.startsWith("mailto:") or target.startsWith("#"):
          continue
        let hash = target.find('#')
        if hash >= 0: target = target[0 ..< hash]
        inc n
        checkpoint f & " -> " & target
        check fileExists(root / f.parentDir / target) or dirExists(root / f.parentDir / target)
    check n > 50
