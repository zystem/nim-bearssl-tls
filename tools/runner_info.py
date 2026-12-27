"""Prints what the dudect run ran on: the CPU, the C compiler, the kernel.

The dudect self-test of a constant-time comparison failed on GitHub runners on 2026-12-26 and
2026-12-27 (|t| 122 and 157) and passed on 2026-12-20 (2.14) and on a laptop; a timing test
depends on the CPU, and the hosted runners do not all have the same one. This puts the facts in the
log and in the step summary ($GITHUB_STEP_SUMMARY), so a failure can be matched with a CPU model.

The CPU is read from /proc/cpuinfo by Python itself; only the compiler is asked, as a program
with an argument list and no shell.
"""
import os
import platform
import subprocess
import sys
from pathlib import Path


def cpu() -> list[str]:
    """Model, microcode, flags that matter here, and the number of logical CPUs."""
    info: dict[str, str] = {}
    count = 0
    for line in Path("/proc/cpuinfo").read_text(encoding="utf-8").splitlines():
        key, _, value = line.partition(":")
        key, value = key.strip(), value.strip()
        if key == "processor":
            count += 1
        elif key in ("model name", "cpu family", "model", "stepping", "microcode") \
                and key not in info:
            info[key] = value
    lines = [f"{k}: {v}" for k, v in info.items()]
    lines.append(f"logical CPUs: {count}")
    return lines


def compiler() -> str:
    done = subprocess.run(["gcc", "--version"], check=False, capture_output=True, text=True)
    return done.stdout.splitlines()[0] if done.stdout else "gcc: not found"


def main() -> int:
    lines = cpu() + [compiler(), f"kernel: {platform.release()}", f"machine: {platform.machine()}"]
    for line in lines:
        print(f"runner_info: {line}")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as f:
            f.write("### The runner of this dudect run\n\n")
            f.write("\n".join(f"- {line}" for line in lines) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
