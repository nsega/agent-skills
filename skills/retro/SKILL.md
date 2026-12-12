---
name: retro
disable-model-invocation: true
description: Looks back at a coding session and suggests changes to the agent's setup, most severe first. Changes nothing itself.
---

# retro

A good outcome is a short list of setup changes, each backed by something that happened in the session, that the user can take or drop one by one.

## Sources

- By default, review the current session. It is already in context, so read no log file.
- When the user names another session, read only that session's `.jsonl` in the current project's own folder under `~/.claude/projects/` (the working directory's path with `/` and `.` turned into `-`). If it is not there, say so and stop. Do not widen the search.
- Never glob across projects, and never read `~/.claude-work`, the second identity's folder, since those logs belong to other work.
- Before reading any log, run `printenv CLAUDE_CONFIG_DIR`. Unset or `$HOME/.claude` is the personal identity. Anything else means `~/.claude/projects/` belongs to another identity: review the current session only and say a named session cannot be read.

## Areas

Look for candidates in each area. Skip an area the session gives no evidence for.

- **Navigation**: files that were hard to find, or hidden links between files that a pointer would expose. Use when finding a piece of information took the agent a long time.
- **Automated checks**: lint, type, test or file-layout checks that would have caught a slip. Read the repo's own check command and CI config first. A repo with no hook and no CI job running its checks is a finding in itself. Use when the agent made a mistake a check could catch.
- **Coding standards**: a rule the reviewer should enforce, or one to clarify or drop. Standards sit with the reviewer, which reads a diff and has context to spare, not with the implementer. Use when a review let a mistake through.
- **Always-loaded instruction files**: guidance in `CLAUDE.md` or `AGENTS.md` (repo or global) that belongs in a check, a doc or a skill. These files load into every session, so keep them to short pointers. Use when such a file is long.
- **Tool cost**: calls that burned tokens or time, and tooling (a CLI, an MCP server) that returns far more than needed. Use when the agent made an expensive call.
- **Rules that change nothing**: instructions that do not alter what the agent does. Use when the instruction files are long and hard to scan.
- **Access to information**: facts the agent lacked, such as dev server logs or read-only access to a service. Use when a key fact was out of the agent's reach.

## Check over rule

A mechanical slip (a fixed pattern, a banned call, a file-location rule) gets a deterministic check: a lint rule, a test, a hook or a CI job, whichever the repo already makes cheapest. Keep a written rule for a real judgement call that no check can make. Before proposing a new check, look for one that exists but is unwired or broken.

## Non-negotiables

- This skill suggests only. It edits no file and runs nothing that changes state, since the user decides which change to make. Reading files, `git log` and a linter in check mode are fine. No `--fix`, no install.
- Work the user would rather delegate is not a setup change: list it and tell the user to run `/friction-log`. Do not log it yourself.
- When a suggestion adds or rewrites steering text, word it by `docs/skill-spec.md` in the agent-skills repo this skill is linked from (two levels up from the real skill folder).

## Output

A numbered list, most severe first. Each item names its area, the evidence from the session, and the change with the file it would touch. If there is nothing to suggest, say so in one line.
