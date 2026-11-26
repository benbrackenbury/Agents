---
name: pr-review
description: >
  Run the T3 delegated PR review: pick a model, send a worktree review
  child, post the verdict on the MR, then fix small findings yourself.
  ALWAYS use for /pr-review, "review with <model>", "GPT Luna review",
  or the same T3 PR review process. Prefer this over improvising a
  delegate or posting a review from the parent model.
metadata:
  author: Ben Brackenbury
  version: "1.0.0"
---

# PR review

Delegated review of the current pull/merge request. Parent does not review the diff itself.

## When

- `/pr-review`
- `/pr-review gpt-6-luna` (or Codex, Claude, Grok, a Cursor model, etc.)
- "review with GPT Luna", "same review process as usual"

If several MRs are in play, the one this thread opened or is watching wins. Otherwise the open MR for the current branch.

## Model

1. Use the model the user named. Do not swap it.
2. If they named none, default to **GPT Luna** on Codex: `providerInstanceId: "codex"`, `model: "gpt-6-luna"`, `options: [{ "id": "reasoningEffort", "value": "high" }]`.
3. Call `orchestrator_capabilities` once this thread, before the first `delegate_task`. Search the catalog for the named model. Settings go in `target.options`. If that provider or model is unavailable, say so and stop. Do not fall back.

Map common names:

| User says | Target |
|---|---|
| (omitted), Luna, GPT Luna, gpt-6-luna | Codex `gpt-6-luna`, reasoning high |
| Codex | Codex default from capabilities |
| Claude / a Claude model | `claudeAgent` plus that model |
| Grok | `grok` plus that model |
| a Cursor slug | `cursor` plus that slug |

## Delegate

`delegate_task`:

- `role: "review"`
- `isolation: "worktree"`
- `mode: "async"` (do not `wait`; reviews outlast 45s)
- `title`: short, includes the model
- `target`: provider, model, options as above

Task brief (keep it short):

- Full MR URL and branch vs base
- What the change is for
- Review the branch diff only
- Return severity (blocker / should-fix / nit), file paths, line-level notes, and a verdict: approve, comment, or request-changes
- Do not push, commit, or post on GitLab/GitHub

Follow the child's `next`. Do not poll (`task_status`, sleep, watchers). Mention the child by its `link`, verbatim.

A later re-review is a **new** `delegate_task`. Never `t3_thread_send`. If the user says skip the delegate or run fewer, `task_cancel` extras and start no replacement.

## When the child returns

1. Post on the MR with `pull_request_review` (not `gh`). Use `expectedHeadSha` from `pull_request_read`. Map the child's verdict: approve / comment / request-changes. Include a line-comment for each should-fix or blocker.
2. **Fix small findings yourself.** Start no delegate for them. Push, then a short `pull_request_respond` revision note (what changed, how to re-check). Resolve threads you addressed. Do not rewrite the original PR body.
3. Leave nits unless the user wants them. Blockers: fix if obvious, otherwise say what is blocking merge.
4. Link the PR with `link_pull_request` if this thread has not already.

Do not merge unless asked.
