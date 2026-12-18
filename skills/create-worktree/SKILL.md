---
name: create-worktree
description: Always use when creating a Git worktree or spinning up an isolated checkout. Prefer this over bare git worktree add.
---

# Create worktree

Run `python3 ~/.agents/skills/create-worktree/scripts/worktree.py` from the source repository.
Pass `--branch NAME` for a requested target branch and `--from REF` for a new branch's starting point (default HEAD).
If Cursor or a prior step created the checkout, use `--existing PATH` to bootstrap it without creating another.
Use `--dry-run` to preview bootstrap in the current checkout or with `--existing PATH`.

Report path, branch, commands run, skips and dirty files. On failure stop and report the error and any remaining steps.
Never stage, commit, amend, push or launch a dev server as part of setup.
