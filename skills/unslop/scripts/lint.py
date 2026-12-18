"""Print advisory prose findings from stdin, ignoring Markdown code."""
import argparse
import re
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--profile", choices=["unslop", "ben"], default="unslop")
args = parser.parse_args()
rules = {
    "punctuation": r"[—“”‘’]",
    "filler": r"\b(in order to|due to the fact that|it is important to note that|let me know if|i hope this helps|great question|certainly!|of course!)",
    "wording": r"\b(additionally|delve|pivotal|leverage|utilize|showcasing|groundbreaking|testament to)\b",
    "formula": r"\bnot just\b.*\bbut\b",
    "decorative emoji": r"^\s*(?:#+|[-*])\s+[\U0001F300-\U0001FAFF]",
}
if args.profile == "ben":
    rules.update(spelling=r"\b(behavior|customize|color|organization|center|analyze)s?\b",
                 padding=r"\b(ensure|going forward|happy to|just wanted to flag)\b")
fence = None
for number, line in enumerate(sys.stdin, 1):
    marker = re.match(r"^\s*(`{3,}|~{3,})", line)
    if fence:
        if line.strip().rstrip(fence[0]) == "" and line.strip().startswith(fence):
            fence = None
        continue
    if marker:
        fence = marker[1]
        continue
    prose = re.sub(r"`[^`]*`", "", line)
    for label, pattern in rules.items():
        for match in re.finditer(pattern, prose, re.I):
            print(f"stdin:{number}: {label}: {match[0]}")
