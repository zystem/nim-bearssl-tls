"""Runs nim-analyzer (the owner's static analyser) on the library: src/bearssl_tls.nim.

The image is ghcr.io/zystem/nim-analyzer, pinned by digest below (Renovate updates it with the
rest). It embeds its own Nim compiler (2.4.2), so the Nim of the runner does not matter; the
dependencies come from the nimble packages the earlier step installed (~/.nimble/pkgs2), mounted
read-only. It writes SARIF 2.1.0 (for GitHub code scanning) and JUnit XML (for check_junit.py)
to build/analyzer/. The exit code is the analyser's: 0 no finding at or above `warning`,
1 findings, 2 the project did not compile (the analysis is incomplete), 3 internal error.

No option turns a rule or a file off, and --fail-level stays at its default: a finding is mended
in the code. The tests and the examples are not part of this run (the library is).

Only docker runs as a program, with an argument list and no shell.
"""
import os
import subprocess
import sys
from pathlib import Path

VERSION = "0.2.0"
IMAGE = ("ghcr.io/zystem/nim-analyzer:0.2.0@"
         "sha256:7cfa10083c6db2a1d6f9c1c6663c893fb75048fced32e627eded5198ca819378")
PROJECT = "src/bearssl_tls.nim"


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    pkgs = Path(os.environ.get("NIMBLE_DIR", Path.home() / ".nimble")) / "pkgs2"
    if not pkgs.is_dir():
        print(f"run_nim_analyzer: {pkgs} is missing: run `nimble install -y --depsOnly` first",
              file=sys.stderr)
        return 2
    out = root / "build" / "junit" / "analyzer"
    sarif = root / "build" / "analyzer"
    out.mkdir(parents=True, exist_ok=True)
    sarif.mkdir(parents=True, exist_ok=True)
    paths = [f"--path:/pkgs/{d.name}" for d in sorted(pkgs.iterdir()) if d.is_dir()]
    cmd = [
        "docker", "run", "--rm",
        "-u", f"{os.getuid()}:{os.getgid()}", "-e", "HOME=/tmp",
        "-v", f"{root}:/w", "-v", f"{pkgs}:/pkgs:ro", "-w", "/w",
        IMAGE,
        "--sarif:build/analyzer/nim-analyzer.sarif",
        "--junit:build/junit/analyzer/nim-analyzer.xml",
        "--path:/w/src", *paths, PROJECT,
    ]
    print(f"run_nim_analyzer: nim-analyzer {VERSION} on {PROJECT}")
    return subprocess.run(cmd, check=False).returncode


if __name__ == "__main__":
    sys.exit(main())
