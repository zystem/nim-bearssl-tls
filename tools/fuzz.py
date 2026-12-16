#!/usr/bin/env python3
"""Build and run the fuzz targets of fuzz/ (clang + libFuzzer, through C).

    python3 -I tools/fuzz.py seeds                    # write the seed corpus (fuzz/corpus/)
    python3 -I tools/fuzz.py build peer_cert          # build/fuzz/peer_cert
    python3 -I tools/fuzz.py run peer_cert [--seconds N] [--corpus DIR]
    python3 -I tools/fuzz.py cfl                      # inside ClusterFuzzLite: every target to $OUT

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


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("seeds")
    sub.add_parser("cfl")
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
    elif a.cmd == "build":
        build(a.target)
    else:
        return run(a.target, a.seconds, a.corpus)
    return 0


if __name__ == "__main__":
    sys.exit(main())
