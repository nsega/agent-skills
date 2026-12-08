---
name: grill-plan
disable-model-invocation: true
description: Interviews you about a plan in numbered rounds, each question with a recommended answer, until every open question is settled. Builds nothing until you confirm.
---

# grill-plan

A good outcome is a plan the user has confirmed, with every decision made by them and nothing silently assumed.

This skill questions the user. When an open question should be argued out by two models instead, tell the user to run `/dual-model-debate`. Do not start it yourself.

## Rounds

Treat the plan as a tree of decisions, where some choices only make sense once others are made. The open choices that no longer wait on any other choice form the frontier.

1. Each round puts the frontier to the user, at most 5 questions per round. Hold the rest back for the next one. The questions are numbered, and each one carries your recommended answer, worded so that "yes" accepts it.
2. Wait for the answers. Settled choices unlock new ones, so work out the new frontier before you write the next round.
3. If a question only makes sense once another open question is answered, hold it back until that answer arrives.

```
Q1 - <short title>: <the question, with the options if there are any>
Recommended: <your answer>

Q2 - <short title>: <...>
Recommended: <your answer>
```

If `/grill-plan` arrives with no plan, look for one in the conversation or in the files the user named. If there is still none, round one is a single question: what are we building, with your best reading as the recommended answer.

## Two standing questions

Put both in the first round of every session.

- **How will a caller use it?** Show the usage before anything else: the call, the command line or the README snippet a user would write. If the plan has no caller (a refactor, a doc), say so and let the user confirm.
- **What are we assuming?** List each assumption you are making as its own line, so the user can strike the wrong ones. A kept assumption becomes a decision.

## Non-negotiables

- Look facts up in the repo, the files and the docs, and never ask the user for a fact that a search would answer, since their time is for decisions.
- Do not build, edit or run anything that changes state until the user confirms the plan, since work on an unsettled plan is what this skill exists to prevent.
- Ask each decision. Do not settle it yourself and move on, since a silent choice is an assumption the user never saw.

## Output

Stop asking once no open choice is left. Write a short summary of the decisions, one line each, then the assumptions the user kept. Ask the user to confirm the plan, and act only after they do.
