## The examples of the documents are built and run, and what they print must be the ```text block
## that follows their run command: examples/inmemory.nim in README.md (the try-it), and
## examples/socket.nim in docs/guides/blocking-socket.md, and examples/chronostls.nim in
## docs/guides/chronos.md (chronos comes with the tasks of bearssl_tls.nimble).

import ./junit
import std/[unittest, os, osproc, strutils]

const root = currentSourcePath.parentDir.parentDir

proc docOutput(doc, example: string): string =
  ## The lines of the first ```text block after the run command of `example` in `doc`.
  let text = readFile(root / doc)
  let at = text.find(example & "\n```")
  doAssert at >= 0, doc & ": no run command of " & example
  let start = text.find("```text\n", at)
  doAssert start >= 0, doc & ": no output block after the run command"
  let stop = text.find("```", start + 8)
  text[start + 8 ..< stop].strip

proc runExample(name: string): tuple[output: string, ok: bool] =
  let exe = root / "build" / name
  let build = execCmdEx("nim c --hints:off --nimcache:" & quoteShell(root / "nimcache" / ("texample_" & name)) &
                        " -o:" & quoteShell(exe) & " " & quoteShell(root / "examples" / (name & ".nim")),
                        workingDir = root)
  checkpoint build.output
  if build.exitCode != 0: return ("", false)
  let run = execCmdEx(quoteShell(exe), workingDir = root)
  checkpoint run.output
  (run.output.strip, run.exitCode == 0)

suite "the examples of the documents":
  test "the example prints what the README shows":
    let (output, ok) = runExample("inmemory")
    check ok
    check output == docOutput("README.md", "examples/inmemory.nim")

  test "the socket example prints what the how-to shows":
    let (output, ok) = runExample("socket")
    check ok
    check output == docOutput("docs/guides/blocking-socket.md", "examples/socket.nim")

  test "the chronos example prints what the how-to shows":
    let (output, ok) = runExample("chronostls")
    check ok
    check output == docOutput("docs/guides/chronos.md", "examples/chronostls.nim")
