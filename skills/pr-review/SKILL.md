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

## Prepare the delegation

Call `orchestrator_capabilities` once this thread before the first delegation. Convert the available models to a JSON array of
`{"providerInstanceId":"codex","model":"gpt-6-luna","default":false}` records, marking only actual provider defaults.
Use the provider IDs from capabilities (codex, claudeAgent, grok or grok-build as applicable).
Pass that array on stdin to

```sh
python3 ~/.agents/skills/pr-review/scripts/review.py task --url "$url" --branch "$branch" --base "$base" --purpose "$purpose" --model "$model"
```

Omit --model when unspecified (GPT Luna, high). Use the requested alias or exact catalog slug.
If unavailable or ambiguous, report it and stop. Never substitute a different model.

Call `delegate_task` with the returned fields, using `brief` as the task instructions. Keep the shared checkout and async mode. Never create a worktree, vhost or app setup for review.

Follow the child's `next`. Do not poll (`task_status`, sleep, watchers). Mention the child by its `link`, verbatim.

A later re-review is a **new** `delegate_task`. Never `t3_thread_send`. If the user says skip the delegate or run fewer, `task_cancel` extras and start no replacement.

## Check the review

Use `review.py footer` with the task's target JSON on stdin to reproduce the exact footer.
Before posting a fallback review, pipe the following JSON shape to `review.py validate --head "$current_sha"` using the latest PR head.
Use the original reviewed SHA, actual target, summary, standalone bodies and inline comments. On stale head, request a fresh review.

```json
{"expectedHeadSha":"...","target":{"providerInstanceId":"...","model":"..."},"verdict":"comment","body":"...","standalone":[],"findings":[{"severity":"should-fix","path":"...","line":1,"comment":"..."}]}
```

Use the validated verdict and post each blocker and should-fix inline. Check the posted review separately.

## When the child returns

1. Verify the child posted its review and line comments on the MR with the model footer. If it failed to post (e.g. missing PR tools or auth), post on its behalf with `pull_request_review` (not `gh` when `pull_request_*` tools exist), `expectedHeadSha` from `pull_request_read`, the child's verdict, a line comment for each blocker or should-fix, and the child's model footer.
2. **Fix small findings yourself.** Start no delegate for them. Push, then post a short `pull_request_respond` revision note (what changed, how to re-check). Resolve threads you addressed. Do not rewrite the original PR body.
3. Leave nits unless the user wants them. Blockers: fix if obvious, otherwise say what is blocking merge.
4. Link the PR with `link_pull_request` if this thread has not already.

Do not merge unless asked.
