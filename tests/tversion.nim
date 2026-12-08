## The version in bearssl_tls.nimble is the newest section of CHANGELOG.md, the sections go down
## in version, and there is no "Unreleased" section (CHANGELOG.md says why).

import ./junit
import std/[unittest, os, strutils]

const root = currentSourcePath.parentDir.parentDir

proc nimbleVersion(): string =
  for line in lines(root / "bearssl_tls.nimble"):
    let s = line.strip
    if s.startsWith("version") and '=' in s:
      return s.split('=', 1)[1].strip.strip(chars = {'"'})
  doAssert false, "no version in bearssl_tls.nimble"

proc sections(): seq[string] =
  ## the heading of each `## ` section of CHANGELOG.md, without the `## `
  for line in lines(root / "CHANGELOG.md"):
    if line.startsWith("## "):
      result.add line[3 .. ^1].strip

proc versionOf(heading: string): string =
  ## "0.1.1 (2026-12-09)" -> "0.1.1"
  heading.splitWhitespace[0]

proc parts(v: string): seq[int] =
  for p in v.split('.'):
    result.add parseInt(p)

proc newer(a, b: string): bool =
  let (x, y) = (parts(a), parts(b))
  for i in 0 ..< max(x.len, y.len):
    let p = if i < x.len: x[i] else: 0
    let q = if i < y.len: y[i] else: 0
    if p != q: return p > q
  false

suite "the version":
  test "every section is a version and a date, and there is no Unreleased":
    let s = sections()
    check s.len > 0
    for h in s:
      check not h.toLowerAscii.startsWith("unreleased")
      let f = h.splitWhitespace
      check f.len == 2
      check f[0].allCharsInSet(Digits + {'.'})
      check f[^1].startsWith('(') and f[^1].endsWith(')')

  test "the sections go down in version":
    let s = sections()
    for i in 1 ..< s.len:
      check newer(versionOf(s[i - 1]), versionOf(s[i]))

  test "the version in bearssl_tls.nimble is the newest section":
    check versionOf(sections()[0]) == nimbleVersion()
