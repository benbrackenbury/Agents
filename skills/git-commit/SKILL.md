---
name: git-commit
description: Add and commit changes to a git repository.
metadata:
  author: Ben Brackenbury
  version: "1.0.0"
---

# Git Commit

Used to add and commit unchecked changes to a git repository.

## Process

Run `python3 ~/.agents/skills/git-commit/scripts/context.py` in the repository for status, staged stats and recent subjects.
Inspect the diff, split unrelated changes into separate commits and stage only intended changes. Check the staged diff before committing.
Run the same helper with `--subject "proposed subject"` to check conventional formatting. Follow a clear local convention if different.
Commit and only push when explicitly requested.

# Message

The commit message should describe the changes as related to the question/prompt
asked by the user as opped to technical details.

For example, instead of "add tailwind hover: modififer to search-button element",
the message should be "add search button hover style".

If technical details would be useful, describe them in the message body.
