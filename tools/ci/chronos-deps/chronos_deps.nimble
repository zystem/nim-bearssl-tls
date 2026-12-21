# Installs what the example of docs/guides/chronos.md needs, for a nimble that does not know
# `taskRequires` (the one of Nim 2.2.12): `nimble install -y --depsOnly` in this folder. The pins
# are those of ../../../bearssl_tls.nimble; the fork of nim-bearssl is named too, so that nimble
# resolves "bearssl" to it for chronos and does not fetch the upstream package of that name.
version     = "0.0.0"
author      = "zystem"
description = "dependencies of the chronos example (CI only)"
license     = "MIT"

requires "nim >= 2.2.12",
         "https://github.com/zystem/nim-bearssl#ce8ff94f2482322ea9ca684f1d456af994ea67bb",
         "https://github.com/status-im/nim-chronos#4df99a511ad12ee90fe758004c22d9e6fac83e60"   # v4.6.0
