"""Inspect repository state and check a proposed subject without staging files."""
import argparse
import json
import re
import subprocess


def git(*args):
    return subprocess.check_output(["git", *args], text=True).rstrip("\n")


def conventional(subject):
    return bool(re.match(r"^[a-z][a-z0-9-]*(\([^)]+\))?!?: \S", subject))


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--subject")
parser.add_argument("--base", help="compare the branch against this Git ref")
args = parser.parse_args()
branch = git("branch", "--show-current")
has_head = subprocess.run(
    ["git", "rev-parse", "--verify", "--quiet", "HEAD"], stdout=subprocess.DEVNULL
).returncode == 0
subjects = git("log", "-10", "--format=%s").splitlines() if has_head else []
count = sum(map(conventional, subjects))
result = dict(branch=branch, status=git("status", "--short"), staged=git("diff", "--cached", "--stat"),
              subjects=subjects, conventional_count=count)
if args.base:
    base = git("rev-parse", "--verify", "--end-of-options", args.base + "^{commit}")
    result.update(base=base, changes=git("diff", "--stat", base + "...HEAD"),
                  commits=git("log", "--oneline", base + "..HEAD"))
print(json.dumps(result, indent=2))
if args.subject is not None:
    if not args.subject.strip() or len(args.subject.splitlines()) != 1:
        parser.error("expected a single nonempty subject")
    if (len(subjects) < 3 or count * 2 >= len(subjects)) and not conventional(args.subject):
        parser.error("expected a conventional subject such as feat(scope): summary")
