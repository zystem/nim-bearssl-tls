#!/usr/bin/env python3
"""Runs scripts of tlsfuzzer (https://github.com/tlsfuzzer/tlsfuzzer) against our server.

    python3 -I tools/tlsfuzzer.py gate  [--key ec|rsa] [--junit DIR]   the scripts that must pass
    python3 -I tools/tlsfuzzer.py table [--key ec|rsa] [--jobs N] [--only PREFIX]   every script, a table

tlsfuzzer and tlslite-ng come from git at the commits below, the python package ecdsa from
PyPI at the version below, all into build/tlsfuzzer/ (network is needed the first time). The
server is tests/tlsfuzzer_server.nim; one is started for each parallel job on a port below 32768.
`gate` runs the scripts in tools/tlsfuzzer-gate.json (name, script, extra arguments, and the probes
it leaves out, each with its reason: a probe without a reason is refused), writes build/junit/tlsfuzzer/tlsfuzzer.xml, and exits 1
if one fails or the file cannot be written. `table` only prints what every script of the checkout does
(rc 0 pass, else the first lines of the failure) and writes build/tlsfuzzer/table.tsv.

Programs are started with argument lists, never through a shell.
"""
import argparse
import concurrent.futures
import json
import os
import pathlib
import re
import socket
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORK = ROOT / "build" / "tlsfuzzer"
TLSFUZZER = "51aad6e9ae42f5b045fa9b76129fe0746631784d"
TLSLITE = "7e95ea1a86c0d42d8d931ff14134d31f01ce1d76"
ECDSA = "ecdsa==0.19.2"
BASE_PORT = 14433          # below 32768, outside the ephemeral range: BASE_PORT + jobs stays below it


def run(cmd, **kw):
    return subprocess.run(cmd, **kw).returncode


def fetch(url: str, commit: str, dest: pathlib.Path) -> None:
    if not dest.is_dir():
        if run(["git", "clone", "-q", url, str(dest)]):
            sys.exit(f"tlsfuzzer: cannot clone {url}")
    if run(["git", "-C", str(dest), "checkout", "-q", commit]):
        sys.exit(f"tlsfuzzer: {url} has no commit {commit}")
    head = subprocess.run(["git", "-C", str(dest), "rev-parse", "HEAD"], capture_output=True,
                          text=True, check=True).stdout.strip()
    if head != commit:
        sys.exit(f"tlsfuzzer: {dest} is at {head}, not {commit}")


def prepare() -> pathlib.Path:
    WORK.mkdir(parents=True, exist_ok=True)
    fetch("https://github.com/tlsfuzzer/tlsfuzzer.git", TLSFUZZER, WORK / "tlsfuzzer")
    fetch("https://github.com/tlsfuzzer/tlslite-ng.git", TLSLITE, WORK / "tlslite-ng")
    venv = WORK / "venv"
    if not venv.is_dir() and run([sys.executable, "-m", "venv", str(venv)]):
        sys.exit("tlsfuzzer: cannot make the virtual environment")
    py = venv / "bin" / "python"
    if run([str(py), "-c", "import ecdsa"], stderr=subprocess.DEVNULL):
        if run([str(venv / "bin" / "pip"), "-q", "install", ECDSA]):
            sys.exit("tlsfuzzer: cannot install ecdsa")
    server = WORK / "server"
    if run(["nim", "c", "-d:release", "--hints:off", "--nimcache:" + str(WORK / "nimcache"),
            "-o:" + str(server), str(ROOT / "tests" / "tlsfuzzer_server.nim")], cwd=ROOT):
        sys.exit("tlsfuzzer: cannot build the server")
    return py


def free(port: int) -> bool:
    s = socket.socket()
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        s.bind(("127.0.0.1", port))
        return True
    except OSError:
        return False
    finally:
        s.close()


def start_server(port: int, key: str, versions: str) -> subprocess.Popen:
    if not free(port):
        sys.exit(f"tlsfuzzer: port {port} is in use")
    log = open(WORK / f"server-{port}.log", "wb")
    p = subprocess.Popen([str(WORK / "server"), str(port), key, versions], stdout=log,
                         stderr=subprocess.STDOUT)
    for _ in range(50):
        if not free(port):
            return p
        time.sleep(0.1)
    p.terminate()
    sys.exit(f"tlsfuzzer: the server did not start on {port}")


def run_script(py: pathlib.Path, port: int, script: str, extra: list[str], timeout: int):
    """Returns (rc, counts line, text)."""
    env = dict(os.environ, PYTHONPATH=".:../tlslite-ng", PYTHONDONTWRITEBYTECODE="1")
    try:
        p = subprocess.run([str(py), "scripts/" + script, "-h", "localhost", "-p", str(port), *extra],
                           cwd=WORK / "tlsfuzzer", env=env, capture_output=True, text=True,
                           errors="replace", timeout=timeout)
        rc, text = p.returncode, p.stdout + p.stderr
    except subprocess.TimeoutExpired as e:
        rc, text = 124, ((e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or ""))
    counts = " ".join(l for l in text.splitlines() if re.match(r"(TOTAL|PASS|FAIL|SKIP|XFAIL|XPASS):", l))
    i = text.find("\nFAILED")
    tail = "\n".join(text[i + 1:].splitlines()[:12]) if i >= 0 else ""
    return rc, counts, (counts + "\n" + tail).strip() if rc else counts


def table(a) -> int:
    py = prepare()
    scripts = sorted(f.name for f in (WORK / "tlsfuzzer" / "scripts").glob("test-*.py")
                     if f.name.startswith(a.only) and not (a.skip and f.name.startswith(a.skip)))
    servers = [start_server(BASE_PORT + i, a.key, "both") for i in range(a.jobs)]
    rows = []
    try:
        def job(item):
            i, s = item
            t0 = time.time()
            rc, counts, _ = run_script(py, BASE_PORT + (i % a.jobs), s, a.extra, a.timeout)
            return s, rc, counts, time.time() - t0
        # one port for each worker: scripts are dealt out in turn, a worker runs its own in order
        lanes = [[(j, s) for j, s in enumerate(scripts) if j % a.jobs == i] for i in range(a.jobs)]
        def lane(items):
            out = []
            for it in items:
                r = job(it)
                print(f"{r[0]} rc={r[1]} {r[2]} ({r[3]:.0f}s)", flush=True)
                out.append(r)
            return out
        with concurrent.futures.ThreadPoolExecutor(a.jobs) as ex:
            for res in ex.map(lane, lanes):
                rows += res
    finally:
        for p in servers:
            p.terminate()
            p.wait()
    rows.sort()
    (WORK / "table.tsv").write_text("".join(f"{s}\t{rc}\t{c}\t{t:.0f}\n" for s, rc, c, t in rows))
    print(f"tlsfuzzer table: {sum(1 for r in rows if r[1] == 0)} of {len(rows)} scripts pass; build/tlsfuzzer/table.tsv")
    return 0


def junit(dest: pathlib.Path, cases) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    root = ET.Element("testsuites")
    suite = ET.SubElement(root, "testsuite", name="tlsfuzzer", tests=str(len(cases)),
                          failures=str(sum(1 for c in cases if not c[1])))
    for name, ok, text in cases:
        case = ET.SubElement(suite, "testcase", classname="tlsfuzzer", name=name)
        if not ok:
            ET.SubElement(case, "failure", message="the script failed").text = text[-4000:]
        ET.SubElement(case, "system-out").text = text[-4000:]
    ET.ElementTree(root).write(dest / "tlsfuzzer.xml", encoding="utf-8", xml_declaration=True)


def gate(a) -> int:
    gate_file = ROOT / "tools" / "tlsfuzzer-gate.json"
    entries = json.loads(gate_file.read_text())
    py = prepare()
    servers = {v: start_server(BASE_PORT + i, a.key, v) for i, v in enumerate(("tls13", "tls12"))}
    ports = {"tls13": BASE_PORT, "tls12": BASE_PORT + 1}
    cases = []
    try:
        for e in entries:
            skipped = e.get("excluded", [])
            for x in skipped:
                if not x.get("reason"):
                    sys.exit(f"tlsfuzzer: the excluded probe {x['probe']!r} of {e['name']} has no reason")
            args = e.get("args", []) + [w for x in skipped for w in ("-x", x["probe"])]
            rc, _, text = run_script(py, ports[e["versions"]], e["script"], args, a.timeout)
            if skipped:
                text += f"\nexcluded probes: {len(skipped)} ({'; '.join(x['probe'] for x in skipped)}); reasons in tools/tlsfuzzer-gate.json"
            print(f"{e['name']} rc={rc} {text.splitlines()[0] if text else ''}", flush=True)
            cases.append((e["name"], rc == 0, text))
    finally:
        for p in servers.values():
            p.terminate()
            p.wait()
    junit(pathlib.Path(a.junit), cases)
    bad = [c[0] for c in cases if not c[1]]
    print("tlsfuzzer: " + ("ok" if not bad else f"FAILED: {bad}"))
    return 1 if bad else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("gate", "table"):
        p = sub.add_parser(name)
        p.add_argument("--key", choices=["ec", "rsa"], default="rsa")
        p.add_argument("--timeout", type=int, default=900)
        if name == "table":
            p.add_argument("--jobs", type=int, default=4)
            p.add_argument("--only", default="")
            p.add_argument("--skip", default="", help="leave out the scripts that start with this")
            p.add_argument("--extra", action="append", default=[], help="an argument for every script (repeat it)")
        else:
            p.add_argument("--junit", default=str(ROOT / "build" / "junit" / "tlsfuzzer"))
    a = ap.parse_args()
    return table(a) if a.cmd == "table" else gate(a)


if __name__ == "__main__":
    sys.exit(main())
