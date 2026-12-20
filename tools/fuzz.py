#!/usr/bin/env python3
"""Build and run the fuzz targets of fuzz/ (clang + libFuzzer, through C).

    python3 -I tools/fuzz.py --seconds N --corpus DIR --crashes DIR --junit FILE
                                                      # the one entry point: every target, N seconds in all
    python3 -I tools/fuzz.py verify FILE [--seconds N]  # check the properties of that JUnit file
    python3 -I tools/fuzz.py seeds                    # write the seed corpus (fuzz/corpus/)
    python3 -I tools/fuzz.py build peer_cert          # build/fuzz/peer_cert
    python3 -I tools/fuzz.py run peer_cert [--seconds N] [--corpus DIR]
    python3 -I tools/fuzz.py cfl                      # inside ClusterFuzzLite: every target to $OUT

The first form is the contract that every fuzzing repository of the user has, and what a runner
calls (Buildbot, later CiNim): it builds the three targets, divides N seconds among them, keeps the
corpus in DIR/<target>/ (copied from fuzz/corpus/<target>/ when that folder is empty, merged with
libFuzzer's -merge=1 at the end so it does not grow without end) and the crashes in
DIR/<target>/, and writes one JUnit file with a case for each target and the properties
seconds_requested, seconds_measured, execs and corpus_files. The saved findings of
fuzz/crashes/<target>/ are replayed first. The exit code is 0 only if no target failed and each one
measured at least 90 % of its seconds. It stops when vm.mmap_rnd_bits is above 28 (an old
AddressSanitizer runtime crashes at start then). It fetches the dependencies with nimble first and then uses no network and no token.

`run` starts the target on a working copy of the corpus (the seeds in the repository stay as they
are), keeps new inputs in build/fuzz/corpus/<target>/ and crashes in build/fuzz/crashes/<target>/,
and writes build/fuzz/junit/<target>.xml (JUnit: one case; a crash, a timeout or an out-of-memory
stop is a failure; a missing or unfinished run is one too). The exit code is the verdict.

Programs are started with an argument list, never through a shell.
"""
import argparse
import base64
import os
import pathlib
import re
import shlex
import shutil
import zipfile
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "build" / "fuzz"
TARGETS = {"peer_cert": ROOT / "fuzz" / "peer_cert.nim",
           "server_records": ROOT / "fuzz" / "server_records.nim",
           "client_records": ROOT / "fuzz" / "client_records.nim"}
SANITIZERS = "address,undefined"


def seeds() -> None:
    out = ROOT / "fuzz" / "corpus" / "peer_cert"
    out.mkdir(parents=True, exist_ok=True)
    for name in ("alice", "bob", "carol"):
        pem = (ROOT / "tests" / "certs" / "ident" / f"{name}.pem").read_text()
        body = "".join(l for l in pem.splitlines() if l and not l.startswith("-----"))
        (out / f"{name}.der").write_bytes(base64.b64decode(body))
    (out / "empty").write_bytes(b"")
    print(f"seeds: {len(list(out.iterdir()))} files in {out}")
    # the first flight of a real peer, for each configuration (written by a Nim program each)
    for name in ("server_records", "client_records"):
        d = ROOT / "fuzz" / "corpus" / name
        subprocess.run(["nim", "c", "-r", "--hints:off", "--mm:orc", "--panics:on",
                        "--nimcache:" + str(BUILD / "nimcache" / f"{name}_seeds"),
                        "-o:" + str(BUILD / f"{name}_seeds"),
                        str(ROOT / "fuzz" / f"{name}_seeds.nim"), str(d)], cwd=ROOT, check=True)
        print(f"seeds: {len(list(d.iterdir()))} files in {d}")


def clang() -> str:
    path = shutil.which("clang")
    if path is None:
        sys.exit("fuzz: clang is needed (libFuzzer is clang's; gcc cannot build it)")
    return path


def link_flags(cflags: list[str]) -> list[str]:
    """The sanitizer flags of CFLAGS that the link needs too (the runtime of AddressSanitizer);
    `fuzzer-no-link` is for compiling only: the engine comes with LIB_FUZZING_ENGINE."""
    return [f for f in cflags if f.startswith("-fsanitize") and "fuzzer" not in f]


def build(target: str, cflags: list[str] | None = None, engine: list[str] | None = None,
          cc: str | None = None, out: pathlib.Path | None = None,
          nimcache: pathlib.Path | None = None) -> pathlib.Path:
    """Builds one target. By default with this file's own flags; ClusterFuzzLite passes its own
    (CFLAGS with the sanitizer, LIB_FUZZING_ENGINE) and the directory for the result."""
    src = TARGETS[target]
    BUILD.mkdir(parents=True, exist_ok=True)
    exe = (out or BUILD) / target
    cc = cc or clang()
    if cflags is None:
        cflags = [f"-fsanitize=fuzzer-no-link,{SANITIZERS}", "-fno-omit-frame-pointer"]
        engine = [f"-fsanitize=fuzzer,{SANITIZERS}"]
    cmd = [
        "nim", "c", "--cc:clang", f"--clang.exe:{cc}", f"--clang.linkerexe:{cc}",
        # --panics:on: a broken `doAssert` must stop the program (libFuzzer sees the abort); as an
        # exception it could be lost between the C frames of the fuzzer
        # -d:useMalloc: Nim's own allocator lives on mmap pages that LeakSanitizer does not scan, so
        # C memory that only Nim objects point to would look lost (as in `nimble asan`)
        "--noMain:on", "--panics:on", "--mm:orc", "-d:useMalloc", "-d:release", "--debugger:native", "--hints:off", "--nimcache:" + str(nimcache or BUILD / "nimcache" / target),
        *[f"--passC:{f}" for f in cflags], *[f"--passL:{f}" for f in link_flags(cflags) + (engine or [])],
        "-o:" + str(exe), str(src),
    ]
    subprocess.run(cmd, cwd=ROOT, check=True)
    return exe


def cfl() -> None:
    """The build step of ClusterFuzzLite (.clusterfuzzlite/build.sh calls this): its environment
    gives the compiler (CC), the flags with the sanitizer (CFLAGS), the fuzzing engine
    (LIB_FUZZING_ENGINE) and the output directory (OUT); each target and its zipped seed corpus
    go to OUT."""
    env = {k: os.environ.get(k, "") for k in ("CC", "CFLAGS", "LIB_FUZZING_ENGINE", "OUT")}
    missing = [k for k, v in env.items() if not v]
    if missing:
        sys.exit(f"fuzz cfl: {', '.join(missing)} must be set (this runs inside ClusterFuzzLite)")
    out = pathlib.Path(env["OUT"])
    out.mkdir(parents=True, exist_ok=True)
    for target in sorted(TARGETS):
        with tempfile.TemporaryDirectory() as cache:      # not in the tree: it may be read-only
            build(target, shlex.split(env["CFLAGS"]), shlex.split(env["LIB_FUZZING_ENGINE"]),
                  cc=env["CC"], out=out, nimcache=pathlib.Path(cache))
        seeds_dir = ROOT / "fuzz" / "corpus" / target
        with zipfile.ZipFile(out / f"{target}_seed_corpus.zip", "w") as z:
            for f in sorted(seeds_dir.iterdir()):
                z.write(f, f.name)
        print(f"fuzz cfl: {target} and its seed corpus are in {out}")


def junit(target: str, seconds: float, failure: str, log: str) -> None:
    d = BUILD / "junit"
    d.mkdir(parents=True, exist_ok=True)
    root = ET.Element("testsuites")                  # the shape tools/check_junit.py reads
    suite = ET.SubElement(root, "testsuite", name=f"fuzz-{target}", tests="1",
                          failures="1" if failure else "0", time=f"{seconds:.1f}")
    case = ET.SubElement(suite, "testcase", classname=f"fuzz.{target}", name="run", time=f"{seconds:.1f}")
    if failure:
        ET.SubElement(case, "failure", message=failure).text = log[-4000:]
    ET.SubElement(suite, "system-out").text = log[-4000:]
    ET.ElementTree(root).write(d / f"{target}.xml", encoding="utf-8", xml_declaration=True)


def run(target: str, seconds: int, corpus: pathlib.Path | None) -> int:
    exe = BUILD / target
    if not exe.exists():
        sys.exit(f"fuzz: {exe} is missing; build it first")
    work = BUILD / "corpus" / target
    crashes = BUILD / "crashes" / target
    work.mkdir(parents=True, exist_ok=True)
    crashes.mkdir(parents=True, exist_ok=True)
    seed_dir = corpus or ROOT / "fuzz" / "corpus" / target
    # the saved findings (fuzz/crashes/<target>/, each one a regression test) are replayed first
    saved = ROOT / "fuzz" / "crashes" / target
    inputs = [str(work), str(seed_dir)] + ([str(saved)] if saved.is_dir() else [])
    cmd = [str(exe), f"-max_total_time={seconds}", "-timeout=10", "-rss_limit_mb=2048",
           f"-artifact_prefix={crashes}/", *inputs]
    env = dict(os.environ, ASAN_OPTIONS="detect_leaks=1:abort_on_error=0",
               UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1")
    t0 = time.time()
    p = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True)
    took = time.time() - t0
    log = p.stdout + p.stderr
    done = re.search(r"Done (\d+) runs in (\d+) second", log)
    found = [f.name for f in crashes.iterdir()]
    failure = ""
    if p.returncode != 0:
        failure = f"exit code {p.returncode}; crash files: {found}"
    elif not done:
        failure = "the run did not finish (no 'Done N runs' line)"
    junit(target, took, failure, log)
    print(f"fuzz {target}: {'FAILED: ' + failure if failure else 'ok'}"
          + (f"; {done.group(1)} runs in {done.group(2)} s" if done else ""))
    return 1 if failure else 0


SHARE_MIN = 0.9        # a target must measure at least this part of its seconds


def check_mmap_rnd() -> None:
    """AddressSanitizer of an old libasan crashes at start now and then when vm.mmap_rnd_bits is
    above 28 (docs/fuzzing.md); a run that counted such a start would be a false result."""
    path = pathlib.Path("/proc/sys/vm/mmap_rnd_bits")
    try:
        bits = int(path.read_text())
    except (OSError, ValueError) as e:
        print(f"fuzz: could not read {path} ({e}); the check of vm.mmap_rnd_bits did not run", flush=True)
        return
    if bits > 28:
        sys.exit(f"fuzz: vm.mmap_rnd_bits is {bits}, above 28: an AddressSanitizer binary crashes at "
                 "start now and then; the owner of the machine sets 28 (sysctl vm.mmap_rnd_bits=28)")


def fuzz_target(exe: pathlib.Path, target: str, seconds: int, corpus: pathlib.Path,
                crashes: pathlib.Path) -> dict:
    """Fuzzes one target for `seconds`, then merges its corpus; returns what happened."""
    cdir = corpus / target
    kdir = crashes / target
    cdir.mkdir(parents=True, exist_ok=True)
    kdir.mkdir(parents=True, exist_ok=True)
    if not any(cdir.iterdir()):
        seed = ROOT / "fuzz" / "corpus" / target
        if seed.is_dir():
            for f in seed.iterdir():
                shutil.copy2(f, cdir / f.name)
    saved = ROOT / "fuzz" / "crashes" / target
    inputs = [str(cdir)] + ([str(saved)] if saved.is_dir() else [])
    env = dict(os.environ, ASAN_OPTIONS="detect_leaks=1:abort_on_error=0",
               UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1")
    before = {f.name for f in kdir.iterdir()}
    t0 = time.time()
    p = subprocess.run([str(exe), f"-max_total_time={seconds}", "-timeout=10", "-rss_limit_mb=2048",
                        f"-artifact_prefix={kdir}/", *inputs],
                       cwd=ROOT, env=env, capture_output=True, text=True, errors="replace")
    measured = time.time() - t0
    log = p.stdout + p.stderr
    done = re.search(r"Done (\d+) runs in (\d+) second", log)
    found = sorted({f.name for f in kdir.iterdir()} - before)
    failure = ""
    if p.returncode != 0:
        failure = f"exit code {p.returncode}; new crash files: {found}"
    elif not done:
        failure = "the run did not finish (no 'Done N runs' line)"
    elif found:
        failure = f"new crash files: {found}"
    if not failure:
        # merge: keep only the inputs that add coverage, so the corpus does not grow without end
        with tempfile.TemporaryDirectory(dir=corpus) as tmp:
            m = subprocess.run([str(exe), "-merge=1", "-rss_limit_mb=2048", tmp, str(cdir)], cwd=ROOT,
                               env=env, capture_output=True, text=True, errors="replace")
            if m.returncode != 0:
                failure = f"the merge of the corpus failed with exit code {m.returncode}"
                log += "\n" + (m.stdout + m.stderr)[-2000:]
            else:
                merged = list(pathlib.Path(tmp).iterdir())
                if not merged:
                    failure = "the merge of the corpus kept no file"
                else:
                    for f in cdir.iterdir():
                        f.unlink()
                    for f in merged:
                        shutil.copy2(f, cdir / f.name)
    return {"target": target, "requested": seconds, "measured": measured,
            "execs": int(done.group(1)) if done else 0, "corpus_files": len(list(cdir.iterdir())),
            "failure": failure, "log": log}


def write_contract_junit(path: pathlib.Path, results: list[dict]) -> None:
    root = ET.Element("testsuites")
    bad = sum(1 for r in results if r["failure"])
    suite = ET.SubElement(root, "testsuite", name="fuzz", tests=str(len(results)), failures=str(bad),
                          time=f"{sum(r['measured'] for r in results):.1f}")
    for r in results:
        case = ET.SubElement(suite, "testcase", classname="fuzz", name=r["target"],
                             time=f"{r['measured']:.1f}")
        props = ET.SubElement(case, "properties")
        for k, v in (("seconds_requested", r["requested"]), ("seconds_measured", f"{r['measured']:.1f}"),
                     ("execs", r["execs"]), ("corpus_files", r["corpus_files"])):
            ET.SubElement(props, "property", name=k, value=str(v))
        if r["failure"]:
            ET.SubElement(case, "failure", message=r["failure"]).text = r["log"][-4000:]
        ET.SubElement(case, "system-out").text = r["log"][-4000:]
    path.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def contract(seconds: int, corpus: pathlib.Path, crashes: pathlib.Path, junit_file: pathlib.Path,
             cache: pathlib.Path | None = None) -> int:
    global BUILD
    check_mmap_rnd()
    if cache is not None:
        # --cache: the packages nimble fetches (NIMBLE_DIR, which nim reads too; HOME for its clones) and the nimcache and
        # the executables go here, and nowhere else: not into the corpus, not into HOME. A wiped
        # folder only makes the next run slower.
        cache.mkdir(parents=True, exist_ok=True)
        os.environ["NIMBLE_DIR"] = str(cache / "nimble")
        # nimble keeps its clones (pkgcache) under HOME even with NIMBLE_DIR set
        (cache / "home").mkdir(exist_ok=True)
        os.environ["HOME"] = str(cache / "home")
        BUILD = cache / "build"
    # the dependencies (nim-bearssl) are fetched here, before the fuzzing starts: the runner has no
    # step of its own for it, and nothing is fetched while the targets run
    if subprocess.run(["nimble", "install", "-y", "--depsOnly"], cwd=ROOT).returncode != 0:
        sys.exit("fuzz: cannot install the dependencies (nimble install --depsOnly)")
    targets = sorted(TARGETS)
    per = max(1, seconds // len(targets))
    results = []
    for target in targets:
        exe = build(target)
        r = fuzz_target(exe, target, per, corpus, crashes)
        short = r["measured"] < SHARE_MIN * per
        if short and not r["failure"]:
            r["failure"] = f"measured {r['measured']:.1f} s of {per} s requested (under {int(SHARE_MIN * 100)} %)"
        results.append(r)
        print(f"fuzz {target}: {'FAILED: ' + r['failure'] if r['failure'] else 'ok'}; {r['execs']} runs, "
              f"{r['measured']:.1f} of {per} s, corpus {r['corpus_files']} files", flush=True)
        write_contract_junit(junit_file, results)       # after each, so a cut run leaves what it did
    bad = [r["target"] for r in results if r["failure"]]
    print("fuzz: " + ("ok" if not bad else f"FAILED: {bad}"))
    return 1 if bad else 0


def verify(path: pathlib.Path, seconds: int | None) -> int:
    """Reads the contract's JUnit file with an XML parser and checks what a runner relies on: one
    case for each target, the four properties, no failure, and 90 % of the seconds measured."""
    root = ET.parse(path).getroot()
    cases = list(root.iter("testcase"))
    names = sorted(c.get("name") for c in cases)
    problems = []
    if names != sorted(TARGETS):
        problems.append(f"cases are {names}, not {sorted(TARGETS)}")
    for c in cases:
        props = {p.get("name"): p.get("value") for p in c.iter("property")}
        for k in ("seconds_requested", "seconds_measured", "execs", "corpus_files"):
            if k not in props:
                problems.append(f"{c.get('name')}: property {k} is missing")
        if c.find("failure") is not None or c.find("error") is not None:
            problems.append(f"{c.get('name')}: failed")
        if "seconds_requested" in props and "seconds_measured" in props:
            if float(props["seconds_measured"]) < SHARE_MIN * float(props["seconds_requested"]):
                problems.append(f"{c.get('name')}: measured under {int(SHARE_MIN * 100)} %")
            if seconds is not None and int(props["seconds_requested"]) > seconds:
                problems.append(f"{c.get('name')}: more seconds than {seconds} requested")
    for p in problems:
        print("fuzz verify:", p)
    print(f"fuzz verify: {len(cases)} cases, {len(problems)} problems")
    return 1 if problems else 0


def main() -> int:
    if len(sys.argv) > 1 and sys.argv[1].startswith("--"):
        ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
        ap.add_argument("--seconds", type=int, required=True)
        ap.add_argument("--corpus", type=pathlib.Path, required=True)
        ap.add_argument("--crashes", type=pathlib.Path, required=True)
        ap.add_argument("--junit", type=pathlib.Path, required=True)
        ap.add_argument("--cache", type=pathlib.Path, help="a folder that outlives the run but may be wiped")
        a = ap.parse_args()
        if a.seconds < 3:
            sys.exit("fuzz: --seconds must be at least 3 (one second for each of three targets)")
        return contract(a.seconds, a.corpus.resolve(), a.crashes.resolve(), a.junit.resolve(),
                        a.cache.resolve() if a.cache else None)
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("seeds")
    sub.add_parser("cfl")
    v = sub.add_parser("verify")
    v.add_argument("file", type=pathlib.Path)
    v.add_argument("--seconds", type=int)
    b = sub.add_parser("build")
    b.add_argument("target", choices=sorted(TARGETS))
    r = sub.add_parser("run")
    r.add_argument("target", choices=sorted(TARGETS))
    r.add_argument("--seconds", type=int, default=60)
    r.add_argument("--corpus", type=pathlib.Path)
    a = ap.parse_args()
    if a.cmd == "seeds":
        seeds()
    elif a.cmd == "cfl":
        cfl()
    elif a.cmd == "verify":
        return verify(a.file, a.seconds)
    elif a.cmd == "build":
        build(a.target)
    else:
        return run(a.target, a.seconds, a.corpus)
    return 0


if __name__ == "__main__":
    sys.exit(main())
