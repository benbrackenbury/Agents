"""Fetch the current guidelines and list matching local files."""
import glob
import json
from pathlib import Path
import sys
import urllib.request

files = set()
for pattern in sys.argv[1:]:
    matches = {name for name in glob.iglob(pattern, recursive=True) if Path(name).is_file()}
    if not matches:
        sys.exit(f"No files matched {pattern}")
    files.update(matches)
if not files:
    sys.exit("Supply file paths or quoted glob patterns")
url = "https://raw.githubusercontent.com/vercel-labs/web-interface-guidelines/main/command.md"
with urllib.request.urlopen(url, timeout=20) as response:
    guidelines = response.read().decode()
if not guidelines.strip():
    sys.exit("Empty guidelines")
print(json.dumps(dict(files=sorted(files), guidelines=guidelines), indent=2))
