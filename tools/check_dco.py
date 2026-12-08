"""Every commit of a pull request carries a Signed-off-by line (the DCO, see DCO.md).

Usage: python3 tools/check_dco.py BASE HEAD

Checks each commit in BASE..HEAD that is not a merge: its message must have a line
`Signed-off-by: Name <address>` with an address that has an @. Commits whose author is a bot
(the author's name ends in "[bot]") are exempt. Prints one line per commit without it, in the
format GitHub Actions shows as an error, and exits 1 if there is any.
"""

import re
import subprocess
import sys

SIGNOFF = re.compile(r"^Signed-off-by: .+ <[^<>@\s]+@[^<>\s]+>$", re.M | re.I)


def git(*args: str) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def main() -> int:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    base, head = sys.argv[1], sys.argv[2]
    bad = 0
    commits = git("rev-list", "--no-merges", f"{base}..{head}").split()
    for c in commits:
        author = git("log", "-1", "--format=%an", c).strip()
        if author.endswith("[bot]"):
            continue
        if not SIGNOFF.search(git("log", "-1", "--format=%B", c)):
            print(f"::error::commit {c} has no Signed-off-by line with an address (use git commit -s)")
            bad += 1
    print(f"dco: {len(commits)} commit(s), {bad} without a sign-off")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
