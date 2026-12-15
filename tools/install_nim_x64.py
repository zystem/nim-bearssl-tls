"""Installs Nim 2.4.0 for linux x86-64 into a directory (the image of ClusterFuzzLite uses it).

    python3 -I tools/install_nim_x64.py /opt

The archive comes from nim-lang.org over https; it is checked against the SHA-256 below (the one
nim-lang.org publishes next to the file, compared on 2026-12-16) before anything is unpacked.
nim-lang.org refuses the default User-Agent of Python's urllib, so the request names itself.
Only the standard library is used: urllib, hashlib, tarfile, no shell.
"""
import hashlib
import sys
import tarfile
import urllib.request
from pathlib import Path

VERSION = "2.4.0"
URL = f"https://nim-lang.org/download/nim-{VERSION}-linux_x64.tar.xz"
SHA256 = "23c1c83d9031c498a2b3ad0bce153b8905710d04eb5922cf8ebd8f9d12125743"
AGENT = "nim-bearssl-tls-build/1 (+https://github.com/zystem/nim-bearssl-tls)"


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: install_nim_x64.py DIRECTORY", file=sys.stderr)
        return 2
    dest = Path(sys.argv[1])
    dest.mkdir(parents=True, exist_ok=True)
    request = urllib.request.Request(URL, headers={"User-Agent": AGENT})
    with urllib.request.urlopen(request, timeout=180) as r:
        data = r.read()
    got = hashlib.sha256(data).hexdigest()
    if got != SHA256:
        print(f"install_nim_x64: SHA-256 is {got}, expected {SHA256}", file=sys.stderr)
        return 1
    archive = dest / f"nim-{VERSION}-linux_x64.tar.xz"
    archive.write_bytes(data)
    with tarfile.open(archive, "r:xz") as t:
        t.extractall(dest, filter="data")                    # refuses paths outside dest
    archive.unlink()
    bindir = dest / f"nim-{VERSION}" / "bin"
    for tool in ("nim", "nimble"):
        if not (bindir / tool).is_file():
            print(f"install_nim_x64: {bindir / tool} is missing", file=sys.stderr)
            return 1
    print(f"install_nim_x64: Nim {VERSION} in {bindir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
