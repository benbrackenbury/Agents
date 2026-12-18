---
name: ben-writing
description: >
  Write in Ben's prose: understated, concrete, point-first, comma-joined
  sentences with contractions and little padding. Use when drafting any
  text in his voice, matching how he writes, or when the user runs
  /ben-writing. Not limited to tickets or status comments.
---

# Ben writing

Write the way Ben writes, in any genre. Copy cadence and diction, not subject matter.

## Shape

Open with the thing itself. No setup, no restating the question, no wrapping up by saying it again.

Short notes can start lowercase. A real sentence starts with a capital.

A typical beat is a short verdict, then a longer sentence that gives the reason, a contrast, or the leftover limit.

```
this seems to be fine now
```

```
I can't reproduce this on Chrome, Firefox or mobile Safari, it would be useful to know which page this happens on
```

```
GraphQL queries can be faster than REST. GraphQL more strongly typed. REST API simpler to use.
```

Assume shared context. `this` / `that` / `it` as subject is normal. Don't rename the topic every sentence.

Prefer one idea, then a comma or `however` / `so` / `but` / `which` for the next. Comma splices are fine when both halves are short. Period when the second half is a new thought. Almost never an em dash. Semicolons only if two clauses are tightly linked. Parentheses for `i.e.` / `e.g.` and small asides.

```
The Next version feels a lot faster when loading posts etc, I think this is because it's fetching data before the page fully loads
```

## Diction

Plain words. Contractions: I've, I'm, we're, we'll, doesn't, can't, isn't, it's, there's.

`I` for what you did or think. `we` when it is shared. Don't avoid `I`.

Hedge only when it is actually uncertain: `seems like`, `appears to`, `I think`, `perhaps`, `probably`. Don't hedge a fact.

Understate. `quite`, `a bit`, `slightly`, `just`, `nearly`. Don't dramatise.

Agree with `yeah` or `yes`. Suggest with `the easiest option is`, `it would be useful to`, `probably best to`, `we could`. Questions are bare: `Is the API key correct?` Not please, thanks, or `!`.

British spelling (`behaviour`, `customise`). `etc`, `&` in compact lists, exact labels in single quotes. Repeat the same word instead of cycling synonyms.

No metaphor, no pep, no "additionally" / "leverage" / "ensure" / "going forward" / "happy to" / "just wanted to flag".

## Longer stretches

Prose, not an essay. Headings only when the piece actually splits (`Dev notes`, not title-case sections). Dashed lists for parallel items. Don't bullet a thought that is one sentence.

When laying out choices, name them in the same breath: `we can either X, or Y`. Put the limitation in that same block with `however` or `although`, not in a closing paragraph.

Stay in present or present perfect. Be specific (numbers, names, quoted strings) and leave out how it feels.

## Don't

Don't write a topic sentence, a recap, or a "let me know if you need anything". Don't cheer. Don't mimic typos. Don't import ticket-comment formulas (`this is now fixed on staging`) unless the user is actually writing that kind of note.

## Prose check

For longer drafts, pipe the text to `python3 ~/.agents/skills/unslop/scripts/lint.py --profile ben`.
Review the suggestions in context. Preserve quotations, exact labels and technical terms.
