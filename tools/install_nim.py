"""Installs Nim 2.4.0 for linux amd64 on a CI runner from the owner's mirror image.

The image is ghcr.io/zystem/nim-upstream (github.com/zystem/nim-alpine), pinned by digest below: the
bytes are fixed by the digest, and nothing is fetched from nim-lang.org, whose outage (HTTP 522,
2026-12-25) failed the first run of dudect before it measured anything. The Nim in it is the
statically linked official 2.4.0 build, in /opt/nim. It is copied out of a container that is never
started, and its bin/ directory is put on the PATH of the later steps of the job (GITHUB_PATH).

Only what Python cannot do runs as a program: docker, with an argument list and no shell.
Docker comes with the GitHub runners. Nim 2.2.12 (the oldest one of the CI matrix) is not in the
mirror: that job still takes it from nim-lang.org.
"""
import os
import subprocess
import sys
from pathlib import Path

VERSION = "2.4.0"
IMAGE = ("ghcr.io/zystem/nim-upstream:2.4.0@"
         "sha256:90010b41fe07ef09c9f489062cf04e5b7cbbeeafb03d90058588deab46f2798c")


def docker(*args: str) -> str:
    done = subprocess.run(["docker", *args], check=True, capture_output=True, text=True)
    return done.stdout.strip()


def main() -> int:
    temp = os.environ.get("RUNNER_TEMP")
    github_path = os.environ.get("GITHUB_PATH")
    if not temp or not github_path:
        print("install_nim: RUNNER_TEMP and GITHUB_PATH must be set (this runs in CI)",
              file=sys.stderr)
        return 2
    target = Path(temp) / f"nim-{VERSION}"
    if target.exists():
        print(f"install_nim: {target} exists already", file=sys.stderr)
        return 2
    docker("pull", "--quiet", IMAGE)
    container = docker("create", IMAGE)
    try:
        docker("cp", f"{container}:/opt/nim", str(target))
    finally:
        docker("rm", container)
    bindir = target / "bin"
    for tool in ("nim", "nimble"):
        if not (bindir / tool).is_file():
            print(f"install_nim: {bindir / tool} is missing", file=sys.stderr)
            return 1
    banner = subprocess.run([str(bindir / "nim"), "--version"], check=True,
                            capture_output=True, text=True).stdout
    if f"Version {VERSION} " not in banner:
        print(f"install_nim: nim says {banner.splitlines()[0]!r}, expected {VERSION}",
              file=sys.stderr)
        return 1
    with open(github_path, "a", encoding="utf-8") as f:
        f.write(f"{bindir}\n")
    print(f"install_nim: Nim {VERSION} in {bindir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
