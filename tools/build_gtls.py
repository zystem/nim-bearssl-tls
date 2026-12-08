"""Compiles src/bearssl_tls/gtls.c alone into build/gtls.o, with warnings as errors.

Usage: python3 tools/build_gtls.py

For the CodeQL workflow (its traced build must compile our C and nothing else) and for a quick
check of the C part. The BearSSL headers are those of the nim-bearssl that bearssl_tls.nimble pins:
the installed package whose nimblemeta.json has that commit (install it with `nimble install -d`);
another installed bearssl (upstream, an older pin) is never taken. CC is honoured, as are CFLAGS
(added after ours).
"""

import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def pinned_bearssl() -> Path:
    """The installed nim-bearssl of the commit that bearssl_tls.nimble requires."""
    m = re.search(r"nim-bearssl#([0-9a-f]{40})", (ROOT / "bearssl_tls.nimble").read_text())
    if not m:
        sys.exit("build_gtls: no nim-bearssl#<commit> in bearssl_tls.nimble")
    pin = m.group(1)
    nimble_dir = Path(os.environ.get("NIMBLE_DIR", Path.home() / ".nimble"))
    for meta in sorted((nimble_dir / "pkgs2").glob("bearssl-*/nimblemeta.json")):
        data = json.loads(meta.read_text())
        if data.get("metaData", data).get("vcsRevision") == pin:
            return meta.parent
    sys.exit(f"build_gtls: nim-bearssl {pin} is not installed in {nimble_dir}; run `nimble install -d`")


def main() -> int:
    inc = pinned_bearssl() / "bearssl" / "csources" / "inc"
    if not (inc / "bearssl.h").is_file():
        sys.exit(f"build_gtls: no bearssl.h in {inc}")
    out = ROOT / "build"
    out.mkdir(exist_ok=True)
    cc = shlex.split(os.environ.get("CC", "cc"))
    cmd = cc + ["-c", "-std=c99", "-W", "-Wall", "-Werror", "-O2", "-I", str(inc),
                *shlex.split(os.environ.get("CFLAGS", "")),
                "-o", str(out / "gtls.o"), str(ROOT / "src" / "bearssl_tls" / "gtls.c")]
    print(" ".join(shlex.quote(c) for c in cmd))
    return subprocess.run(cmd, cwd=ROOT).returncode


if __name__ == "__main__":
    sys.exit(main())
