"""Checks a release tag, for .github/workflows/tag.yml (and to try it locally).

Usage: python3 -I tools/check_tag.py vX.Y.Z

A release of this library is only a tag signed with the SSH key of a maintainer: there is no file
to publish. This checks that the tag is "v" + the version in bearssl_tls.nimble, that this version
is the newest section of CHANGELOG.md, that the tag is an annotated tag, and that its signature is
good for a key of docs/allowed_signers. It exits 1 if any of that is not so. `git tag -v` is run
with the argument list, never through a shell.
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def nimble_version() -> str:
    m = re.search(r'^version\s*=\s*"([^"]+)"', (ROOT / "bearssl_tls.nimble").read_text(), re.M)
    if not m:
        sys.exit("check_tag: no version in bearssl_tls.nimble")
    return m.group(1)


def newest_section() -> str:
    m = re.search(r"^## (\S+)", (ROOT / "CHANGELOG.md").read_text(), re.M)
    if not m:
        sys.exit("check_tag: no section in CHANGELOG.md")
    return m.group(1)


def git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True)


def check(tag: str) -> list[str]:
    problems = []
    v = nimble_version()
    if tag != "v" + v:
        problems.append(f"the tag {tag} is not v{v}, the version of bearssl_tls.nimble")
    if newest_section() != v:
        problems.append(f"the newest section of CHANGELOG.md is {newest_section()}, not {v}")
    kind = git("cat-file", "-t", f"refs/tags/{tag}")
    if kind.stdout.strip() != "tag":
        problems.append(f"{tag} is not an annotated tag (git cat-file -t says {kind.stdout.strip() or kind.stderr.strip()!r})")
    else:
        signers = ROOT / "docs" / "allowed_signers"
        out = git("-c", f"gpg.ssh.allowedSignersFile={signers}", "tag", "-v", tag)
        text = out.stdout + out.stderr
        if out.returncode != 0 or 'Good "git" signature' not in text:
            problems.append(f"the signature of {tag} is not good for a key of docs/allowed_signers: {text.strip()[:300]}")
        else:
            print(next(l for l in text.splitlines() if 'Good "git" signature' in l))
    return problems


def main() -> int:
    if len(sys.argv) != 2 or not re.fullmatch(r"v\d+\.\d+\.\d+", sys.argv[1]):
        sys.exit("usage: check_tag.py vX.Y.Z")
    problems = check(sys.argv[1])
    for p in problems:
        print("::error::" + p)
    if not problems:
        print(f"check_tag: {sys.argv[1]} = bearssl_tls.nimble {nimble_version()} = CHANGELOG.md {newest_section()}, signed")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
