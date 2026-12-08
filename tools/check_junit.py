"""Checks the JUnit XML that the test programs wrote (tests/junit.nim).

Usage: python3 tools/check_junit.py [--allow-skip=NAME]... DIR NAME...

For each NAME, DIR/NAME.xml must exist and parse (a file that a program left unclosed does
not), hold at least one test case, and have no failure, no error and no skipped case. A
program named by --allow-skip may skip (the run that cannot do it says why, and another run
does it); its skipped cases are still printed. Prints one line per program and a total;
exits 1 if anything is wrong.
"""

import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def check(path: Path, may_skip: bool) -> tuple[int, int, int, list[str]]:
    """Returns (cases, failed, skipped, problems) for one result file."""
    if not path.is_file():
        return 0, 0, 0, ["missing"]
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as e:
        return 0, 0, 0, [f"not valid XML (the program did not finish?): {e}"]
    if root.tag != "testsuites":
        return 0, 0, 0, [f"root element is <{root.tag}>, not <testsuites>"]
    cases = failed = skipped = 0
    problems = []
    for case in root.iter("testcase"):
        cases += 1
        name = case.get("name", "?")
        if case.find("failure") is not None or case.find("error") is not None:
            failed += 1
            problems.append(f"failed: {name}")
        if case.find("skipped") is not None:
            skipped += 1
            if may_skip:
                print(f"  skipped, allowed here: {name}")
            else:
                problems.append(f"skipped: {name}")
    if cases == 0:
        problems.append("no test case")
    return cases, failed, skipped, problems


def main() -> int:
    allow = {a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--allow-skip=")}
    args = [a for a in sys.argv[1:] if not a.startswith("--allow-skip=")]
    if len(args) < 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    folder = Path(args[0])
    names = args[1:]
    total = bad = 0
    for name in names:
        cases, failed, skipped, problems = check(folder / f"{name}.xml", name in allow)
        total += cases
        state = "ok" if not problems else "FAIL"
        print(f"{name}: {cases} cases, {failed} failed, {skipped} skipped: {state}")
        for p in problems:
            print(f"  {p}")
        if problems:
            bad += 1
    print(f"junit: {len(names)} programs, {total} cases, {bad} with problems")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
