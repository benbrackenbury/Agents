"""Build review inputs locally. Reads a normalized capability list from stdin."""
import argparse
import json
import sys


def resolve(name, catalog):
    alias = name.casefold()
    if alias in ("luna", "gpt luna", "gpt-6-luna"):
        provider, model = "codex", "gpt-6-luna"
    elif alias in ("codex", "claude", "grok"):
        provider, model = {"claude": "claudeAgent"}.get(alias, alias), None
    else:
        provider, model = None, name
    matches = [item for item in catalog
               if (not provider or item["providerInstanceId"] == provider)
               and (item["model"] == model if model else item.get("default"))]
    if len(matches) != 1:
        raise ValueError("Requested model unavailable or ambiguous")
    item = matches[0]
    target = {key: item[key] for key in ("providerInstanceId", "model")}
    if model == "gpt-6-luna":
        target["options"] = [{"id": "reasoningEffort", "value": "high"}]
    return target


def footer(target):
    options = [f"{o['id']}: {o['value']}" for o in target.get("options", [])]
    details = [target["providerInstanceId"], *options]
    return "---\n*Reviewed by `{}` (`{}`)*".format(target["model"], "`, `".join(details))


def validate(report, head):
    if not head or report["expectedHeadSha"] != head:
        raise ValueError("Review is stale")
    if report["verdict"] not in ("approve", "comment", "request-changes"):
        raise ValueError("Invalid verdict")
    ending = footer(report["target"])
    for body in [report["body"], *report.get("standalone", [])]:
        if not body.rstrip().endswith(ending):
            raise ValueError("Missing or incorrect review footer")
    for finding in report["findings"]:
        if finding["severity"] == "nit":
            continue
        if finding["severity"] not in ("blocker", "should-fix"):
            raise ValueError("Unknown severity")
        if not (finding["path"] and finding["line"] > 0 and finding["comment"].strip()):
            raise ValueError("Missing inline comment or location")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True, dest="action")
    task = commands.add_parser("task")
    task.add_argument("--model", default="Luna")
    for key in ("url", "branch", "base", "purpose"):
        task.add_argument("--" + key, required=True)
    commands.add_parser("footer")
    commands.add_parser("validate").add_argument("--head", required=True)
    args = parser.parse_args()
    data = json.load(sys.stdin)
    if args.action == "validate":
        validate(data, args.head)
    elif args.action == "footer":
        print(footer(data))
    else:
        target = resolve(args.model, data)
        brief = f"""Review {args.url} ({args.branch} against {args.base}). {args.purpose}
Read only the branch diff via Git or PR tools. No checkout, vhost, app setup, edits, commits or pushes.
Post via pull_request_review with expectedHeadSha from pull_request_read, otherwise gh/glab.
Use approve, comment or request-changes. Comment inline on every blocker and should-fix.
Return verdict, severity-grouped findings with paths and lines, and posting confirmation.
Reviewer: {json.dumps(target)}. End summary and standalone comments with this exact footer:

{footer(target)}"""
        print(json.dumps(dict(role="review", isolation="shared", mode="async",
                              title="Review with " + target["model"], target=target,
                              brief=brief), indent=2))


if __name__ == "__main__":
    try:
        main()
    except (KeyError, TypeError, ValueError) as error:
        sys.exit(f"Invalid review input: {error}")
