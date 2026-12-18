"""Inspect a GitHub PR or GitLab MR and compare it with the last reported SHA."""
import argparse
import json
import subprocess


def run(*args):
    return subprocess.check_output(args, text=True).strip()


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("provider", choices=["github", "gitlab"])
parser.add_argument("--request", help="number or URL, defaults to current branch")
parser.add_argument("--since", help="last reported commit")
args = parser.parse_args()
request = [args.request] if args.request else []
if args.provider == "github":
    data = json.loads(run("gh", "pr", "view", *request, "--json",
                          "url,state,headRefOid,headRefName,baseRefName"))
    result = dict(url=data["url"], state=data["state"], head=data["headRefOid"],
                  branch=data["headRefName"], base=data["baseRefName"])
else:
    data = json.loads(run("glab", "mr", "view", *request, "--output", "json"))
    result = dict(url=data["web_url"], state=data["state"], head=data["sha"],
                  branch=data["source_branch"], base=data["target_branch"])
if args.since:
    old, head = [run("git", "rev-parse", "--verify", "--end-of-options", ref + "^{commit}")
                 for ref in (args.since, result["head"])]
    result["commits"] = run("git", "log", "--oneline", old + ".." + head)
    result["changes"] = run("git", "diff", "--stat", old, head)
    result["removed"] = run("git", "log", "--oneline", head + ".." + old)
print(json.dumps(result, indent=2))
