---
name: pr-description
description: >-
  Write a short pull request body: Why, What, Verification (commands run,
  before/after evidence for a behavior change) and one merge-risk line, in
  about 25 lines. Use when asked to write, draft or fill in a PR body or PR
  description, or a repo's PR template, or when opening a pull request.
  Never adds a "Generated with" line or a session URL. NOT for: polishing the
  English of an existing draft (proofread-english) or reviewing a PR (pr-review).
---

# PR description

A reviewer learns why the change exists, what it touches, how it was proved
and how risky the merge is, in under a minute.

```markdown
## Why
One or two sentences: the problem or the goal.
## What
- A few bullets, one per real change.
## Verification
- `<command>`: <result>. Before: <old output>. After: <new output>.

Merge risk: two-way door, blast radius: <one word>
```

- Keep this order and drop any heading that would be empty. Hard cap of
  about 25 lines, in plain, short sentences with no em dashes.
- Verification lists the commands you ran and what they printed. A behavior
  change shows the output before and after.
- Write `one-way door` when the merge is hard to undo (a migration, a removed
  API, data sent out). The blast radius is one word for what could break.
- Never add the "Generated with" line, a session URL or a `Claude-Session:`
  reference, since the user's repos are public and session links stay out.
- Never paste issue URLs into code or code comments, since links rot there.
  Link the issue from the PR body instead.

## When rules conflict

1. The target repo's PR template over this shape, since its maintainers
   expect it: keep its sections and fill them in this style.
2. An upstream repo's own AI or attribution policy over the user's defaults,
   since it is their project.
