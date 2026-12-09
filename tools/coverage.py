"""Statement coverage of the library by its tests, measured with gcov.

Usage: python3 tools/coverage.py [--min PERCENT] [--out DIR]

Builds every test program of bearssl_tls.nimble with `--coverage` and `--lineDir:on` (so that the
C that Nim generates points back at the lines of the .nim files), runs it, and reads gcov's JSON
for the three files of the library: src/bearssl_tls.nim, src/bearssl_tls/peerid.nim and
src/bearssl_tls/gtls.c. A line counts if gcov says code was generated for it; it is covered if
any test ran it. The tests themselves, the standard library and BearSSL are not counted.

Prints one line per file and the total, writes DIR/coverage.txt (the uncovered lines) and
DIR/junit/coverage.xml (one test case: the total is at least --min), and exits 1 below --min
(default 80) or when a test program fails. The test programs also write their own JUnit XML to
DIR/junit/, checked by tools/check_junit.py.
"""

import gzip
import json
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIBRARY = ["src/bearssl_tls.nim", "src/bearssl_tls/peerid.nim", "src/bearssl_tls/gtls.c"]


def tests() -> list[str]:
    """The test programs, as bearssl_tls.nimble lists them."""
    text = (ROOT / "bearssl_tls.nimble").read_text()
    block = re.search(r"const tests = \[(.*?)\]", text, re.S)
    if not block:
        sys.exit("coverage: no `const tests` in bearssl_tls.nimble")
    return re.findall(r'"(tests/[^"]+\.nim)"', block.group(1))


def build_and_run(test: str, out: Path, extra: str) -> bool:
    name = Path(test).stem
    cache = out / "nimcache" / (name + extra.replace(" ", "").replace(":", "_").replace("-", ""))
    cmd = ["nim", "c", "-r", "--hints:off", "--lineDir:on", "--passC:--coverage",
           "--passL:--coverage", "--nimcache:" + str(cache), "-o:" + str(out / "bin" / name)]
    cmd += extra.split() + [test]
    env = dict(os.environ, BEARSSL_TLS_JUNIT=str(out / "junit" / ("plain" if not extra else "c99")))
    r = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"coverage: {test} {extra} failed (exit {r.returncode}):\n{r.stdout[-3000:]}{r.stderr[-3000:]}")
        return False
    return True


def gcov_lines(out: Path) -> dict[str, dict[int, int]]:
    """{library file: {line: count}} over every .gcda under out/nimcache."""
    counts: dict[str, dict[int, int]] = {f: {} for f in LIBRARY}
    work = out / "gcov"
    shutil.rmtree(work, ignore_errors=True)
    work.mkdir(parents=True)
    for gcda in sorted((out / "nimcache").rglob("*.gcda")):
        r = subprocess.run(["gcov", "--json-format", "--object-directory", str(gcda.parent), str(gcda)],
                           cwd=work, capture_output=True, text=True)
        if r.returncode != 0:
            sys.exit(f"coverage: gcov failed on {gcda}:\n{r.stderr}")
        for gz in work.glob("*.gcov.json.gz"):
            data = json.loads(gzip.decompress(gz.read_bytes()))
            gz.unlink()
            for f in data.get("files", []):
                path = Path(f["file"])
                if not path.is_absolute():
                    path = (Path(data.get("current_working_directory", ROOT)) / path)
                try:
                    rel = path.resolve().relative_to(ROOT).as_posix()
                except ValueError:
                    continue
                if rel not in counts:
                    continue
                for ln in f.get("lines", []):
                    n = ln["line_number"]
                    counts[rel][n] = counts[rel].get(n, 0) + ln["count"]
    return counts


def junit(path: Path, ok: bool, message: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    suites = ET.Element("testsuites")
    suite = ET.SubElement(suites, "testsuite", name="coverage", tests="1",
                          failures="0" if ok else "1", errors="0", skipped="0")
    case = ET.SubElement(suite, "testcase", name="statement coverage of the library", classname="coverage")
    if not ok:
        ET.SubElement(case, "failure", message=message).text = message
    ET.ElementTree(suites).write(path, encoding="utf-8", xml_declaration=True)


def main() -> int:
    args = sys.argv[1:]
    minimum = 80.0
    out = ROOT / "build" / "coverage"
    while args:
        a = args.pop(0)
        if a == "--min":
            minimum = float(args.pop(0))
        elif a == "--out":
            out = Path(args.pop(0)).resolve()
        else:
            sys.exit(__doc__)
    shutil.rmtree(out, ignore_errors=True)
    (out / "bin").mkdir(parents=True)
    failed = [t + extra for extra in ("", " --passC:-std=c99") for t in tests()
              if not build_and_run(t, out, extra)]
    counts = gcov_lines(out)
    total = covered = 0
    report = []
    for f in LIBRARY:
        lines = counts[f]
        n, c = len(lines), sum(1 for v in lines.values() if v > 0)
        total += n
        covered += c
        pct = 100.0 * c / n if n else 0.0
        print(f"{f}: {c} of {n} lines, {pct:.1f}%")
        missed = sorted(k for k, v in lines.items() if v == 0)
        report.append(f"{f}: not run: {', '.join(map(str, missed)) or 'none'}")
    pct = 100.0 * covered / total if total else 0.0
    print(f"total: {covered} of {total} lines, {pct:.1f}% (at least {minimum:.0f}% required)")
    (out / "coverage.txt").write_text("\n".join(report) + f"\ntotal {pct:.1f}%\n")
    ok = pct >= minimum and not failed and total > 0
    why = (f"test programs failed: {', '.join(failed)}" if failed
           else f"{pct:.1f}% is below {minimum:.0f}%")
    junit(out / "junit" / "coverage.xml", ok, "" if ok else why)
    if not ok:
        print("coverage: FAIL: " + why)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
