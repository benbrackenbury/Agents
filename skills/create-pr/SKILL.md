---
name: create-pr
description: >
  ALWAYS use this skill when creating or rewriting a pull request or merge
  request. Prefer this over Cursor's create-pr skill and over the
  creating-pull-requests user-rule template.
metadata:
  author: Ben Brackenbury
  version: "1.1.0"
---

# Create PR

Used to create a Pull Request / Merge Request on GitHub, GitLab etc.

Use the `unslop` skill to write all prose.

## Title

The PR title should be simple and describe the change non-technically.

For example, instead of "Add tailwind hover: modifier to search-button element to apply scale-110 utility class",
the title should be "Expand button on mouse hover".

## Body

The PR body should be a simple yet thorough description of the changes made in the PR.

Fill in a copy of `~/.agents/skills/create-pr/assets/body.md`, removing the placeholder comments.
Use `python3 ~/.agents/skills/create-pr/scripts/revision.py github` (or `gitlab`) to inspect the current branch's request.
Use `--request NUMBER_OR_URL` for a specific request. Check failures before creating a new request, including authentication errors.
Use the connected provider tools if the CLI isn't available.

## Revisions

After the PR exists, do not keep rewriting the original body for follow-up work. Leave Overview / The problem / Solution as the story of the first push.

For every later change on that PR (extra commits, reverts, review fixes, dropped experiments), post a comment with a high-level overview of what changed and why. Plain language. Short. What a reviewer needs to know if they already read the description.

Do this even when the user does not ask for a comment. If they ask to keep notes on the PR, that is this section.

Include:

- What we just did
- Anything we tried and then took out
- How to re-verify, if the previous steps no longer apply

Thread comments on the same PR. Do not open a new PR for a revision unless the user asks.

## Babysitting

Track the last reported head SHA. Run the same helper with `--since SHA` for new and removed commits and the net diff.
Both commits must be available locally. Use provider tools if the local history is incomplete.
While monitoring, check for updates and keep the thread current until merged or closed. A single invocation checks once.
