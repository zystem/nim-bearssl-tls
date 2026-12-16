#!/usr/bin/env python3
"""TIMECOP: runs the scenarios of tests/timecop.nim under Valgrind memcheck, with our private key
marked undefined (gtls.c, -DGTLS_TIMECOP), and fails on a branch or an address that depends on it.

    python3 -I tools/timecop.py [--opt O1|release] [SCENARIO ...]

One Valgrind run per scenario; the result of each is a case in build/timecop/junit/timecop.xml
(the JUnit format, `tools/check_junit.py` reads it). A report is dropped only when its function,
file and line are in tests/timecop-known.json (each with its reason); the run says how many it
dropped, fails on any other report, and fails on an entry of that file that no run saw (so the file
cannot go stale). Two self-tests keep the tool honest: `selftest-leaky` must be reported (a branch
on a secret) and `selftest-ct-eq` must not (our ct_eq on a secret).

Programs are started with an argument list, never through a shell. Valgrind must be installed;
without it the run says so and fails (it does not pass).
"""
import argparse
import collections
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "timecop"
SCENARIOS = ["tls13-ec", "tls12-ec", "tls13-rsa", "tls12-rsa", "tls13-mutual-ec", "tls12-mutual-ec"]
SELFTESTS = ["selftest-leaky", "selftest-ct-eq"]


def build(opt: str) -> pathlib.Path:
    exe = OUT / "timecop"
    OUT.mkdir(parents=True, exist_ok=True)
    flags = ["-d:release"] if opt == "release" else ["--passC:-O1"]
    cmd = ["nim", "c", "--hints:off", "--mm:orc", "--panics:on", "-d:useMalloc", "--debugger:native",
           *flags, "--passC:-g", "--nimcache:" + str(OUT / f"nimcache-{opt}"), "-o:" + str(exe),
           str(ROOT / "tests" / "timecop.nim")]
    subprocess.run(cmd, cwd=ROOT, check=True)
    return exe


def valgrind(exe: pathlib.Path, scenario: str) -> tuple[int, str, list[dict]]:
    """Runs one scenario; returns (exit code of the program, its output, the reports)."""
    with tempfile.TemporaryDirectory() as d:
        xml = pathlib.Path(d) / "vg.xml"
        p = subprocess.run(
            ["valgrind", "-q", "--xml=yes", f"--xml-file={xml}", "--track-origins=yes", str(exe), scenario],
            cwd=ROOT, capture_output=True, text=True)
        reports = []
        try:
            root = ET.parse(xml).getroot()
        except (ET.ParseError, FileNotFoundError) as e:
            return p.returncode, p.stdout + p.stderr + f"\nno valid Valgrind XML: {e}", [{"broken": True}]
        for err in root.iter("error"):
            frames = err.findall("stack/frame")
            top = frames[0]
            reports.append({"kind": err.findtext("kind"), "function": top.findtext("fn"),
                            "file": top.findtext("file"), "line": top.findtext("line"),
                            "stack": [f"{f.findtext('fn')} ({f.findtext('file')}:{f.findtext('line')})"
                                      for f in frames[:6]]})
        return p.returncode, p.stdout + p.stderr, reports


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--opt", choices=["O1", "release"], default="release")
    ap.add_argument("scenarios", nargs="*")
    a = ap.parse_args()
    if shutil.which("valgrind") is None:
        print("timecop: valgrind is not installed here: NOT RUN (a pass would mean nothing)", file=sys.stderr)
        return 2
    known_doc = json.loads((ROOT / "tests" / "timecop-known.json").read_text())
    known = {(k["function"], k["file"], str(k["line"])): k for k in known_doc["known"]}
    exe = build(a.opt)
    names = a.scenarios or (SELFTESTS + SCENARIOS)
    seen = collections.Counter()
    cases = []        # (name, seconds, failure text or "", note)
    for name in names:
        t0 = time.time()
        code, out, reports = valgrind(exe, name)
        took = time.time() - t0
        dropped = unknown = 0
        fresh = []
        for r in reports:
            key = (r.get("function"), r.get("file"), r.get("line"))
            if name.startswith("selftest-"):
                fresh.append(r)
            elif key in known:
                seen[key] += 1
                dropped += 1
            else:
                fresh.append(r)
        failure = ""
        if code != 0:
            failure = f"the scenario exited with {code}: {out[-600:]}"
        elif name == "selftest-leaky":
            if not fresh:
                failure = "Valgrind did NOT report the branch on a secret: the tool is blind"
        elif fresh:
            failure = f"{len(fresh)} report(s) not in tests/timecop-known.json:\n" + "\n".join(
                f"  {r.get('kind')} at {' <- '.join(r.get('stack', ['?']))}" for r in fresh[:8])
        note = f"{len(reports)} reports, {dropped} dropped as known" if not name.startswith("selftest-") \
            else f"{len(reports)} reports"
        cases.append((name, took, failure, note))
        print(f"timecop {name}: {'FAILED' if failure else 'ok'} ({note}, {took:.0f} s)")
        if failure:
            print(failure)
    # an entry of the known list that no run saw is stale (only judged when every scenario ran)
    if not a.scenarios:
        stale = [k for k in known if k not in seen]
        if stale:
            cases.append(("known-list-is-current", 0.0,
                          "entries that no run saw (the file is stale, or BearSSL changed): " +
                          ", ".join(f"{f}:{l}" for _, f, l in stale), ""))
            print("timecop: stale entries:", stale)
    d = OUT / "junit"
    d.mkdir(parents=True, exist_ok=True)
    root = ET.Element("testsuites")
    suite = ET.SubElement(root, "testsuite", name="timecop", tests=str(len(cases)),
                          failures=str(sum(1 for c in cases if c[2])))
    for name, took, failure, note in cases:
        case = ET.SubElement(suite, "testcase", classname="timecop", name=name, time=f"{took:.1f}")
        if failure:
            ET.SubElement(case, "failure", message=failure.splitlines()[0][:200]).text = failure
        ET.SubElement(case, "system-out").text = note
    ET.ElementTree(root).write(d / "timecop.xml", encoding="utf-8", xml_declaration=True)
    bad = [c for c in cases if c[2]]
    print(f"timecop: {len(cases)} cases, {len(bad)} failed; valgrind {subprocess.run(['valgrind', '--version'], capture_output=True, text=True).stdout.strip()}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
