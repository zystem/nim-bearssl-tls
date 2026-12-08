## The try-it of the README: examples/inmemory.nim is built and run, and what it prints must be
## the ```text block that follows the run command in README.md.

import ./junit
import std/[unittest, os, osproc, strutils]

const root = currentSourcePath.parentDir.parentDir

proc readmeOutput(): string =
  ## The lines of the first ```text block after `examples/inmemory.nim` in README.md.
  let readme = readFile(root / "README.md")
  let at = readme.find("examples/inmemory.nim\n```")
  doAssert at >= 0, "README: no run command of the example"
  let start = readme.find("```text\n", at)
  doAssert start >= 0, "README: no output block after the run command"
  let stop = readme.find("```", start + 8)
  readme[start + 8 ..< stop].strip

suite "the README's try-it":
  test "the example prints what the README shows":
    let exe = root / "build" / "inmemory"
    let build = execCmdEx("nim c --hints:off --nimcache:" & quoteShell(root / "nimcache" / "texample") &
                          " -o:" & quoteShell(exe) & " " & quoteShell(root / "examples" / "inmemory.nim"),
                          workingDir = root)
    checkpoint build.output
    check build.exitCode == 0
    let run = execCmdEx(quoteShell(exe), workingDir = root)
    check run.exitCode == 0
    check run.output.strip == readmeOutput()
