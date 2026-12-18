---
name: pr-review
description: >
  Run the T3 delegated PR review: pick a model, send a shared-checkout
  review child to review and post comments on the MR with a model footer,
  then fix small findings yourself. Do not spin a worktree or vhost for a
  review. ALWAYS use for /pr-review, "review with <model>", "GPT Luna
  review", or the same T3 PR review process. Prefer this over improvising
  a delegate or posting a review from the parent model.
metadata:
  author: Ben Brackenbury
  version: "1.2.0"
---

# PR review

Delegated review of the current pull/merge request. Parent does not review the diff itself.

## When

- `/pr-review`
- `/pr-review gpt-6-luna` (or Codex, Claude, Grok, a Grok Build model, etc.)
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
| a Grok Build slug | `grok-build` plus that slug |

## Delegate

`delegate_task`:

- `role: "review"`
- `isolation: "shared"` — never `"worktree"`. A review reads the MR diff. A new checkout, Apache/nginx vhost, `composer install`, or site bootstrap just to comment on a PR is wasted time. Do not create those yourself either, and tell the child not to.
- `mode: "async"` (do not `wait`; reviews outlast 45s)
- `title`: short, includes the model
- `target`: provider, model, options as above

Task brief (keep it short):

- Full MR URL and branch vs base
- What the change is for
- Review the branch diff only (git / PR tools). Do not make a worktree, vhost, extra clone, or runnable app.
- Post the review directly on the PR/MR using `pull_request_review` (with `expectedHeadSha` from `pull_request_read`) when available, or `gh`/`glab` otherwise. Map the verdict (`approve`, `comment`, or `request-changes`) and add inline line comments for every blocker and should-fix.
- Include the model footer (see below) at the bottom of the review body, and on any standalone comment posted outside a review. Pass the exact model, provider, and options in the brief so the child does not have to guess.
- Return the verdict, severity-grouped findings (blocker / should-fix / nit), file paths, line-level notes, and confirm whether the review was posted.
- Do not commit, push, or edit repository files.

Follow the child's `next`. Do not poll (`task_status`, sleep, watchers). Mention the child by its `link`, verbatim.

A later re-review is a **new** `delegate_task`. Never `t3_thread_send`. If the user says skip the delegate or run fewer, `task_cancel` extras and start no replacement.

## Review footer

Every review summary and standalone comment posted on the PR/MR must end with a footer identifying the reviewer:

```markdown
---
*Reviewed by `<model>` (`<provider>`, `<relevant options, e.g. reasoning: high>`)*
```

Omit the options part if none were set.

## When the child returns

1. Verify the child posted its review and line comments on the MR with the model footer. If it failed to post (e.g. missing PR tools or auth), post on its behalf with `pull_request_review` (not `gh` when `pull_request_*` tools exist), `expectedHeadSha` from `pull_request_read`, the child's verdict, a line comment for each blocker or should-fix, and the child's model footer.
2. **Fix small findings yourself.** Start no delegate for them. Push, then post a short `pull_request_respond` revision note (what changed, how to re-check). Resolve threads you addressed. Do not rewrite the original PR body.
3. Leave nits unless the user wants them. Blockers: fix if obvious, otherwise say what is blocking merge.
4. Link the PR with `link_pull_request` if this thread has not already.

Do not merge unless asked.
