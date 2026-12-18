"""Create a linked worktree or bootstrap an existing checkout."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import secrets
import shlex
import string
import subprocess
import sys


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root, text=True).rstrip("\n")


def plan(root):
    files = set(git(root, "ls-files", "-z", "--cached", "--others",
                    "--exclude-standard").split("\0"))
    directories = {root}
    for name in files:
        if set(Path(name).parts[:-1]) & {"vendor", "node_modules", ".venv", ".yarn"}:
            continue
        if Path(name).name in ("composer.json", "package.json"):
            directories.add((root / name).parent)
    installs, builds = [], []
    for path in sorted(directories):
        if not path.resolve().is_relative_to(root):
            raise ValueError(f"Package outside checkout: {path}")
        if (path / "package.json").is_file():
            manager = next((pm for lock, pm in [
                ("pnpm-lock.yaml", "pnpm"), ("yarn.lock", "yarn"),
                ("bun.lock", "bun"), ("bun.lockb", "bun")
            ] if (path / lock).is_file()), "npm")
            scripts = json.loads((path / "package.json").read_text()).get("scripts", {})
            version = next((p / name for p in dict.fromkeys([path, root])
                            for name in (".nvmrc", ".node-version") if (p / name).is_file()), None)
            prefix = []
            if version:
                prefix = ["bash", "-ec", """
v=$1
shift
if command -v fnm >/dev/null; then
    exec fnm exec --using="$v" -- "$@"
fi
source "${NVM_DIR:-$HOME/.nvm}/nvm.sh" --no-use
nvm use "$v"
exec "$@"
""", "node-version", version.read_text().strip()]
            installs.append((path, [prefix + [manager, "install"]]))
            for script in ("prod", "production", "build"):
                if script in scripts:
                    builds.append((path, [prefix + [manager, "run", script]]))
                    break
            else:
                print(f"{path}: skipped build (no production script)")
        if (path / "composer.json").is_file():
            installs.append((path, [["composer", "install"], ["composer", "dump-autoload"]]))
    for marker, command in [("Gemfile", "bundle install"), ("go.mod", "go mod download"),
                            ("Cargo.toml", "cargo fetch")]:
        if (root / marker).is_file():
            installs.append((root, [command.split()]))
    if (root / "pyproject.toml").is_file():
        command = "uv sync" if (root / "uv.lock").is_file() else "pip install -e ."
        installs.append((root, [command.split()]))
    elif (root / "requirements.txt").is_file():
        installs.append((root, [["pip", "install", "-r", "requirements.txt"]]))
    return installs, builds


def run_job(job, preview=False):
    path, commands = job
    for command in commands:
        print(f"{path}: {shlex.join(command)}", flush=True)
        if not preview:
            subprocess.run(command, cwd=path, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--existing", type=Path, help="bootstrap this worktree root")
    parser.add_argument("--branch")
    parser.add_argument("--from", dest="start")
    parser.add_argument("--dry-run", action="store_true", help="preview bootstrap in current or existing checkout")
    args = parser.parse_args()
    if (args.existing or args.dry_run) and (args.branch or args.start):
        parser.error("branch and start apply only to creation")
    root = Path(git(args.existing or ".", "rev-parse", "--show-toplevel")).resolve()
    if args.existing and args.existing.resolve() != root:
        parser.error("expected the worktree root")
    if not args.existing and not args.dry_run:
        while True:
            token = "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(4))
            dest = Path.home() / ".cursor/worktrees" / root.name / token
            branch = args.branch or "cursor/" + token
            exists = git(root, "branch", "--list", "--format=%(refname:short)", "--", branch)
            if not dest.exists() and (args.branch or not exists):
                break
        git(root, "check-ref-format", "--branch", branch)
        if exists and args.start:
            parser.error("existing branch already has a start point")
        options = [] if exists else ["-b", branch]
        git(root, "worktree", "add", *options, "--", str(dest),
            branch if exists else (args.start or "HEAD"))
        root = dest.resolve()
    before = git(root, "rev-parse", "HEAD")
    print(root, git(root, "branch", "--show-current") or before, flush=True)
    installs, builds = plan(root)
    if args.dry_run:
        for job in installs + builds:
            run_job(job, True)
        return
    try:
        # Parent and nested package managers may write to the same workspace.
        with ThreadPoolExecutor(max_workers=4) as pool:
            for depth in sorted({len(path.parts) for path, _ in installs}):
                jobs = [job for job in installs if len(job[0].parts) == depth]
                list(pool.map(run_job, jobs))
        for job in builds:
            run_job(job)
    finally:
        dirty = git(root, "status", "--short")
        if dirty:
            print("Warning: dirty worktree", dirty, sep="\n", file=sys.stderr)
        if git(root, "rev-parse", "HEAD") != before:
            raise ValueError("Bootstrap changed HEAD, inspect the worktree")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
