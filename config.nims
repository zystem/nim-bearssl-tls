switch("path", thisDir() & "/src")
switch("mm", "orc")
switch("panics", "on")
# Without nimble (a sandbox, a machine with no network): point at a checkout of nim-bearssl.
if existsEnv("NIM_BEARSSL"): switch("path", getEnv("NIM_BEARSSL"))
