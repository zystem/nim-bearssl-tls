## Imported first by every test program: the results go to the console, for a person, and to
## `$BEARSSL_TLS_JUNIT/<program>.xml` (default `build/junit`) in the JUnit format, for
## `tools/check_junit.py`, which reads it with an XML parser. The file is closed when the program
## exits normally; a program that dies leaves it unclosed, and the check counts that as a failure.

{.used.}   # imported for what it does when it loads, not for a name

import std/[unittest, streams, os, exitprocs]

let junitDir = getEnv("BEARSSL_TLS_JUNIT", "build/junit")
createDir(junitDir)
let junitFile = junitDir / getAppFilename().splitFile.name & ".xml"
let junit = newJUnitOutputFormatter(newFileStream(junitFile, fmWrite))
addOutputFormatter(defaultConsoleFormatter())   # adding one formatter drops the default
addOutputFormatter(junit)
addExitProc(proc () = junit.close())
