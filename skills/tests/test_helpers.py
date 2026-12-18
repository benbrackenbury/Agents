"""Run with python3 -B -m unittest discover -s tests."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Helpers(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.repo = self.home / "example repo"
        self.repo.mkdir()
        self.env = dict(os.environ, HOME=str(self.home), PATH=f"{self.home}:{os.environ['PATH']}")
        self.cmd("git", "init", "-b", "main")
        self.cmd("git", "config", "user.email", "test@example.invalid")
        self.cmd("git", "config", "user.name", "Test")
        self.cmd("git", "commit", "--allow-empty", "-m", "test: init")

    def cmd(self, *args, stdin="", fails=False):
        result = subprocess.run(args, cwd=self.repo, env=self.env, text=True,
                                input=stdin, capture_output=True)
        self.assertEqual(bool(result.returncode), fails, result.stdout + result.stderr)
        return result.stdout.strip()

    def helper(self, skill, *args, **kwargs):
        script, = (ROOT / skill / "scripts").glob("*.py")
        return self.cmd(sys.executable, "-B", script, *args, **kwargs)

    def fake(self, name, body):
        path = self.home / name
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)

    def test_worktree(self):
        self.fake("pnpm", 'echo "$*" >> "$HOME/log"')
        self.fake("composer", 'echo "$*" >> "$HOME/php"')
        self.fake("npm", "exit 1")
        package = self.repo / "sub module"
        package.mkdir()
        (package / "package.json").write_text('{"scripts":{"build":"","prod":"","dev":""}}')
        (package / "pnpm-lock.yaml").touch()
        (self.repo / "composer.json").write_text("{}")
        (self.repo / ".gitignore").write_text("node_modules/\n")
        (self.repo / "node_modules").mkdir()
        (self.repo / "node_modules/package.json").write_text("{}")
        self.assertNotIn("node_modules", self.helper("create-worktree", "--dry-run"))
        self.assertFalse((self.home / "log").exists())
        (self.repo / "vendor").mkdir()
        (self.repo / "vendor/composer.json").write_text("{}")
        self.cmd("git", "add", ".")
        self.cmd("git", "commit", "-m", "test: fixtures")
        self.helper("create-worktree")
        folder = self.home / ".cursor/worktrees" / self.repo.name
        tree, = folder.iterdir()
        self.assertRegex(tree.name, "^[a-z0-9]{4}$")
        self.assertEqual(self.cmd("git", "-C", tree, "branch", "--show-current"), "cursor/" + tree.name)
        self.assertEqual((self.home / "log").read_text().splitlines(), ["install", "run prod"])
        self.assertEqual((self.home / "php").read_text().splitlines(), ["install", "dump-autoload"])
        self.cmd("git", "branch", "topic")
        self.helper("create-worktree", "--branch", "topic")
        self.fake("pnpm", "exit 1")
        self.helper("create-worktree", "--existing", tree, fails=True)
        self.assertEqual(len(list(folder.iterdir())), 2)

    def test_inventory(self):
        base = self.home / ".agents"
        base.mkdir()
        header = "| Name | Hostname | Always on |\n| --- | --- | --- |\n"
        personal = base / "COMPUTERS.md"
        local = base / "COMPUTERS.local.md"
        personal.write_text(header + "| Other | other.invalid | True |\n")
        self.helper("computers", "list", fails=True)
        row = f"| My Box | `{socket.gethostname()}` | False |\n"
        local.write_text(header + row)
        self.helper("computers", "resolve", "Other", fails=True)
        data = json.loads(self.helper("computers", "resolve", "my box"))
        self.assertIs(data["machines"][0]["Always on"], False)
        self.assertEqual(json.loads(self.helper("computers", "current"))["source"], str(local))
        personal.write_text(header + row)
        self.assertEqual(json.loads(self.helper("computers", "current"))["source"], str(personal))
        personal.write_text(header + row * 2)
        self.helper("computers", "current", fails=True)

    def test_review(self):
        args = ("pr-review", "task", "--url", "url", "--branch", "topic", "--base", "main",
                "--purpose", "test")
        self.helper(*args, stdin="[]", fails=True)
        catalog = '[{"model":"gpt-6-luna","providerInstanceId":"codex"}]'
        task = json.loads(self.helper(*args, stdin=catalog))
        self.assertEqual((task["isolation"], task["mode"]), ("shared", "async"))
        footer = self.helper("pr-review", "footer", stdin=json.dumps(task["target"]))
        self.assertTrue(task["brief"].endswith(footer))
        finding = dict(severity="blocker", path="file", line=1, comment="issue")
        report = dict(expectedHeadSha="abc", verdict="request-changes", target=task["target"],
                      body=footer, findings=[finding])
        check = ("pr-review", "validate", "--head")
        self.helper(*check, "abc", stdin=json.dumps(report))
        self.helper(*check, "def", stdin=json.dumps(report), fails=True)
        finding["comment"] = ""
        self.helper(*check, "abc", stdin=json.dumps(report), fails=True)

    def test_git_and_revision(self):
        self.helper("git-commit", "--subject", "missing prefix", fails=True)
        self.helper("git-commit", "--subject", "fix: example")
        self.cmd("git", "commit", "--allow-empty", "-m", "fix: example")
        head = self.cmd("git", "rev-parse", "HEAD")
        for provider, cli, fields in [
            ("github", "gh", dict(url="u", headRefName="b", baseRefName="a", headRefOid=head)),
            ("gitlab", "glab", dict(web_url="u", source_branch="b", target_branch="a", sha=head)),
        ]:
            self.fake(cli, "echo '" + json.dumps(dict(fields, state="open")) + "'")
            result = json.loads(self.helper("create-pr", provider, "--since", "HEAD^"))
            self.assertIn("fix: example", result["commits"])
            self.assertEqual(result["removed"], "")

    def test_prose(self):
        text = "color\n`color`\n```\ncolor\n```\n"
        self.assertEqual(self.helper("unslop", "--profile", "ben", stdin=text),
                         "stdin:1: spelling: color")

    def test_guidelines(self):
        (self.repo / "page.tsx").touch()
        script = ROOT / "web-design-guidelines/scripts/guidelines.py"
        mock = """import io, runpy, sys, urllib.request
urllib.request.urlopen = lambda url, timeout: io.BytesIO(b'rules')
runpy.run_path(sys.argv.pop(1))"""
        data = json.loads(self.cmd(sys.executable, "-c", mock, script, "*.tsx", "page.tsx"))
        self.assertEqual(data, {"files": ["page.tsx"], "guidelines": "rules"})
