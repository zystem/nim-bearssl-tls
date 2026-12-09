"""The files of a release, for .github/workflows/release.yml (and to try it locally).

Usage:
  python3 tools/release_files.py check vX.Y.Z
  python3 tools/release_files.py make vX.Y.Z DIR

check: the tag is "v" + the version in bearssl_tls.nimble, and that version is the newest section
       of CHANGELOG.md. Exits 1 otherwise.
make:  writes into DIR
       bearssl_tls-X.Y.Z.tar.gz        the sources at the tag (git archive), with a .sha256 file
       bearssl_tls.spdx.json           the SBOM (SPDX 2.3): this package, the nim-bearssl fork at
                                       the commit bearssl_tls.nimble pins, and the BearSSL fork at
                                       the commit that nim-bearssl records for it
       bearssl_tls.openvex.json        a copy of vex/bearssl_tls.openvex.json
       notes.md                        the CHANGELOG section of the version, for the release page

syft, which other projects use for the SBOM, does not read nimble's requirements, so the SBOM is
written here from bearssl_tls.nimble. The BearSSL commit is read from bearssl/csources.versions of
the pinned nim-bearssl, fetched over HTTPS from GitHub (raw.githubusercontent.com).
"""

import hashlib
import json
import re
import subprocess
import sys
import urllib.request
import uuid
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPO = "https://github.com/zystem/nim-bearssl-tls"


def nimble_version() -> str:
    m = re.search(r'^version\s*=\s*"([^"]+)"', (ROOT / "bearssl_tls.nimble").read_text(), re.M)
    if not m:
        sys.exit("release_files: no version in bearssl_tls.nimble")
    return m.group(1)


def changelog_section(version: str) -> str:
    """The text of the section `## <version> (...)` of CHANGELOG.md, without its heading."""
    text = (ROOT / "CHANGELOG.md").read_text()
    parts = re.split(r"^## ", text, flags=re.M)
    for p in parts[1:]:
        if p.split()[0] == version:
            return p.split("\n", 1)[1].strip()
    sys.exit(f"release_files: no section {version} in CHANGELOG.md")


def newest_section() -> str:
    m = re.search(r"^## (\S+)", (ROOT / "CHANGELOG.md").read_text(), re.M)
    if not m:
        sys.exit("release_files: no section in CHANGELOG.md")
    return m.group(1)


def check(tag: str) -> None:
    v = nimble_version()
    problems = []
    if tag != "v" + v:
        problems.append(f"the tag {tag} is not v{v}, the version of bearssl_tls.nimble")
    if newest_section() != v:
        problems.append(f"the newest section of CHANGELOG.md is {newest_section()}, not {v}")
    for p in problems:
        print("::error::" + p)
    if problems:
        sys.exit(1)
    print(f"release_files: {tag} = bearssl_tls.nimble {v} = CHANGELOG.md {v}")


def pinned_nim_bearssl() -> str:
    m = re.search(r"nim-bearssl#([0-9a-f]{40})", (ROOT / "bearssl_tls.nimble").read_text())
    if not m:
        sys.exit("release_files: no nim-bearssl#<commit> in bearssl_tls.nimble")
    return m.group(1)


def bearssl_of(nim_bearssl: str) -> tuple[str, str]:
    """(version of the nim-bearssl fork, BearSSL commit) from its bearssl/csources.versions."""
    url = f"https://raw.githubusercontent.com/zystem/nim-bearssl/{nim_bearssl}/bearssl/csources.versions"
    with urllib.request.urlopen(url, timeout=60) as r:
        lines = [l.split() for l in r.read().decode().splitlines() if l.strip() and not l.startswith("#")]
    if not lines or len(lines[-1]) != 2:
        sys.exit(f"release_files: {url} has no `version commit` line")
    return lines[-1][0], lines[-1][1]


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def sbom(version: str, archive: Path) -> dict:
    nb = pinned_nim_bearssl()
    nb_version, bearssl = bearssl_of(nb)
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    pkg = lambda spdx_id, name, ver, url, lic, supplier, extra=None: {
        "SPDXID": spdx_id, "name": name, "versionInfo": ver, "downloadLocation": url,
        "licenseConcluded": lic, "licenseDeclared": lic, "copyrightText": "NOASSERTION",
        "supplier": supplier, "filesAnalyzed": False, **(extra or {})}
    return {
        "spdxVersion": "SPDX-2.3",
        "dataLicense": "CC0-1.0",
        "SPDXID": "SPDXRef-DOCUMENT",
        "name": f"bearssl_tls-{version}",
        "documentNamespace": f"{REPO}/releases/v{version}/sbom-{uuid.uuid4()}",
        "creationInfo": {"created": now, "creators": ["Tool: tools/release_files.py"]},
        "documentDescribes": ["SPDXRef-bearssl-tls"],
        "packages": [
            pkg("SPDXRef-bearssl-tls", "bearssl_tls", version, f"git+{REPO}@v{version}", "MIT",
                "Organization: zystem",
                {"packageFileName": archive.name,
                 "checksums": [{"algorithm": "SHA256", "checksumValue": sha256(archive)}],
                 "externalRefs": [{"referenceCategory": "PACKAGE-MANAGER", "referenceType": "purl",
                                   "referenceLocator": f"pkg:github/zystem/nim-bearssl-tls@v{version}"}]}),
            pkg("SPDXRef-nim-bearssl", "bearssl (nim-bearssl, fork zystem/nim-bearssl)", nb_version,
                f"git+https://github.com/zystem/nim-bearssl@{nb}", "Apache-2.0 OR MIT", "Organization: zystem",
                {"externalRefs": [{"referenceCategory": "PACKAGE-MANAGER", "referenceType": "purl",
                                   "referenceLocator": f"pkg:github/zystem/nim-bearssl@{nb}"}]}),
            pkg("SPDXRef-bearssl", "BearSSL (fork zystem/BearSSL, TLS 1.3)", bearssl,
                f"git+https://github.com/zystem/BearSSL@{bearssl}", "MIT", "Organization: zystem",
                {"externalRefs": [{"referenceCategory": "PACKAGE-MANAGER", "referenceType": "purl",
                                   "referenceLocator": f"pkg:github/zystem/BearSSL@{bearssl}"}]}),
        ],
        "relationships": [
            {"spdxElementId": "SPDXRef-DOCUMENT", "relationshipType": "DESCRIBES",
             "relatedSpdxElement": "SPDXRef-bearssl-tls"},
            {"spdxElementId": "SPDXRef-bearssl-tls", "relationshipType": "DEPENDS_ON",
             "relatedSpdxElement": "SPDXRef-nim-bearssl"},
            {"spdxElementId": "SPDXRef-nim-bearssl", "relationshipType": "CONTAINS",
             "relatedSpdxElement": "SPDXRef-bearssl"},
        ],
    }


def make(tag: str, out: Path) -> None:
    check(tag)
    version = tag[1:]
    out.mkdir(parents=True, exist_ok=True)
    archive = out / f"bearssl_tls-{version}.tar.gz"
    subprocess.run(["git", "archive", "--format=tar.gz", f"--prefix=bearssl_tls-{version}/",
                    "-o", str(archive), tag], cwd=ROOT, check=True)
    (out / (archive.name + ".sha256")).write_text(f"{sha256(archive)}  {archive.name}\n")
    (out / "bearssl_tls.spdx.json").write_text(json.dumps(sbom(version, archive), indent=2) + "\n")
    (out / "bearssl_tls.openvex.json").write_bytes((ROOT / "vex" / "bearssl_tls.openvex.json").read_bytes())
    notes = changelog_section(version)
    notes += ("\n\nVerify the files before use: "
              f"{REPO}/blob/{tag}/docs/verifying-releases.md\n")
    (out / "notes.md").write_text(notes)
    for f in sorted(out.iterdir()):
        print(f"{f.name}  {f.stat().st_size} bytes")


def main() -> None:
    a = sys.argv[1:]
    if len(a) == 2 and a[0] == "check":
        check(a[1])
    elif len(a) == 3 and a[0] == "make":
        make(a[1], Path(a[2]).resolve())
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
