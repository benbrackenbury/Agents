"""Resolve machines only in the inventory available on this host."""
import argparse
import json
from pathlib import Path
import socket


def inventory(path):
    rows = []
    header = None
    for line in path.read_text().splitlines():
        if not line.startswith("|"):
            continue
        cells = [cell.strip().strip("`") for cell in line.strip("| ").split("|")]
        if cells[:2] == ["Name", "Hostname"]:
            header = cells
        elif header and cells[0].strip("-:"):
            if len(cells) != len(header) or not cells[1]:
                raise ValueError(f"Invalid inventory row in {path}")
            row = dict(zip(header, cells))
            row["Always on"] = {"true": True, "false": False}[row["Always on"].lower()]
            rows.append(row)
    if not rows:
        raise ValueError(f"No computers in {path}")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["list", "current", "resolve"])
    parser.add_argument("name", nargs="?")
    args = parser.parse_args()
    if (args.action == "resolve") != bool(args.name):
        parser.error("only resolve takes a machine name")
    base = Path.home() / ".agents"
    host = socket.gethostname().casefold()
    path = base / "COMPUTERS.md"
    rows = inventory(path)
    if not any(row["Hostname"].casefold() == host for row in rows):
        path = base / "COMPUTERS.local.md"
        rows = inventory(path)
    if args.action != "list":
        keys = ["Hostname"] if args.action == "current" else ["Name", "Hostname"]
        query = (args.name or host).casefold()
        rows = [row for row in rows if any(row[key].casefold() == query for key in keys)]
        if len(rows) != 1:
            parser.error("unknown or ambiguous machine in active inventory")
    print(json.dumps({"source": str(path), "machines": rows}, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        raise SystemExit(str(error))
