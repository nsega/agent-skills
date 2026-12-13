# agent-skills

Personal, git-managed [Agent Skills](https://docs.claude.com/en/docs/claude-code/skills)
for Claude Code (and optionally Codex).

Each skill lives at `skills/<name>/SKILL.md` in this repo and is **per-folder
symlinked** into every Claude skills dir, so editing a skill here takes effect
immediately: no copy step. The same `SKILL.md` format works for Codex.

## Skills

| Skill | Invoked | What it does | Use when |
|---|---|---|---|
| `cross-repo-context` | model | Work across sibling repos (`../other-repo`) as if they were a monorepo | You mention "the other repo" / "the public repo" / a `../` path, or want work in one repo to draw on context from another |
| `desktop-organizer` | user: `/desktop-organizer` | Sort loose screenshots/PDFs into themed, dated folders | `/desktop-organizer`, typed by you |
| `dual-model-debate` | user: `/dual-model-debate` | Two-model dialectic that decides a question (Claude + GPT via codex): each argues its honest read, they exchange, and a neutral Claude synthesizes a recommended decision that surfaces the disagreements | `/dual-model-debate`, typed by you |
| `dual-model-review` | user: `/dual-model-review` | Two-model review of a PR or design doc (Claude plus a blind second lab: GPT via Codex by default, GLM or Kimi via OpenCode Zen as alternates), disagreements surfaced for the human | `/dual-model-review`, typed by you |
| `explain-with-slides` | model | Explain a new technology as diagram-first slides with detailed speaker notes beside each slide, in one self-contained `.html` (slide left, notes right, arrow keys to move). Shares `illustrate-with-html`'s design system, and ships a template, a worked example and a deck checker | You want to learn or get up to speed on a topic and slides plus notes would land better than a long report: "explain X as slides", "teach me how Raft works" |
| `friction-log` | model | Maintain a personal friction log in an Obsidian vault | "log friction: X", "show friction log", weekly review, or graduating items ("shipped: X", "drop: X") |
| `grill-plan` | user: `/grill-plan` | Interviews you about a plan in numbered rounds, each question with a recommended answer, until the open questions are settled. Always asks how a caller will use it and what is being assumed, and builds nothing until you confirm | `/grill-plan`, typed by you |
| `illustrate-with-html` | model | Explain/visualize anything as a single self-contained `.html` file | You want to *see* something rather than read it (a workflow, architecture, timeline, or report), even if you never say "diagram" |
| `oss-lab` | user: `/oss-lab` | Issue Scout loop for Kubernetes OSS contributions: a launchd job that hourly applies zero-token hard filters to new issues, scores the survivors against a weighted OKR rubric, and routes them to Todoist or a holding queue | `/oss-lab`, typed by you |
| `pr-description` | model | Write a short PR body: Why, What, Verification (commands run, before/after evidence for a behavior change) and one merge-risk line, in about 25 lines. Follows the repo's own PR template when there is one, and never adds a "Generated with" line or a session URL | You ask Claude to write or draft a PR description or PR body, or it opens a pull request for you |
| `proofread-english` | model | Proofread an English draft (Slack, email, PR description, doc, post): corrected text ready to paste plus a short fix list with one reason per fix. Light (errors only) or polish mode, keeps the register, and enforces the house style (no em dashes, no "It's not X, it's Y", semicolons only when needed) with a zero-token checker | You paste English and ask to "proofread", "check my English", "make it natural", or "校正して" |
| `pr-review` | model | Verification-based PR review: every finding backed by a concrete check, verdicts over candidates | You want a merge verdict with evidence on a PR or diff: the default for "review this PR" |
| `pr-review-report` | user: `/pr-review-report` | Background PR review with a PR-specific brief: main reads the change and decides how to review it, a read-only subagent verifies and saves a Markdown report, and main gets a short notice. Reruns after fixes track each earlier finding by ID (Fixed / Still open / Regression) | `/pr-review-report <PR> [--effort high] [--fresh]`, typed by you |
| `pr-visual-review` | model | PR review with sequence/class/flow diagrams (only when structurally warranted) | You need the *structure* of a change: call flow, blast radius, class relationships |
| `repo-deepwiki` | model | Generate a DeepWiki-style, citation-heavy architecture wiki for a repo | Onboarding to or documenting a codebase: "describe this repo", "architecture overview", "how is this project structured?" |
| `retro` | user: `/retro` | Looks back at a session and suggests changes to the agent's setup across seven areas (navigation, automated checks, coding standards, always-loaded instruction files, tool cost, rules that change nothing, access to information), most severe first. Prefers a deterministic check over a written rule, reads only this project's session logs, and changes nothing itself | `/retro`, typed by you |

Current model IDs and effort defaults for the two `dual-model-*` skills live in
`models/dual-model.json`; edit it, then run `make models`.

## Sources and targets

`make install` links from **two sources** into **every Claude config dir**:

- **This repo's `skills/`**: all of them.
- **A curated subset of [anthropics/skills](https://github.com/anthropics/skills)**
  (default: `mcp-builder`, `skill-creator`), linked from a local clone of that
  repo rather than copied, so the clone stays the upstream-tracking source of
  truth. Set `UPSTREAM_REPO` to wherever your clone lives; if it isn't cloned,
  the step is silently skipped and `make install` still works.

Targets default to one skills dir per Claude Code identity
(`~/.claude/skills` and `~/.claude-work/skills`); `install`, `uninstall`,
and `status` run against every dir in `CLAUDE_SKILLS_DIRS`.

## Layout

```
skills/<name>/SKILL.md   # one folder per skill (+ any assets the skill needs)
models/dual-model.json   # model IDs and defaults for the dual-model-* skills (`make models` copies it into each)
templates/SKILL.md       # frontmatter scaffold used by `make new`
scripts/link.sh          # install | uninstall | status | unmanaged  (see script header)
scripts/new.sh           # scaffold a new skill folder
docs/specs/              # design specs, one per feature: YYYY-MM-DD-<topic>-design.md
docs/plans/              # implementation plans, one per feature: YYYY-MM-DD-<feature>.md
docs/skill-spec.md       # how to write a SKILL.md: the six spec components
Makefile                 # the entrypoint (see below)
wiki.md                  # architecture wiki for this repo (generated by repo-deepwiki)
```

For a deeper architecture walkthrough (how the Makefile, `link.sh`, and the
skills dirs fit together), see [wiki.md](wiki.md), generated by this repo's own
`repo-deepwiki` skill.

## Usage

```sh
make install      # symlink all skills (repo + upstream subset) into every Claude skills dir
make status       # link state per skill (ok / missing / wrong / blocked) + unmanaged entries
make uninstall    # remove ONLY the symlinks that point back into the source repos
make new name=my-skill   # scaffold skills/my-skill/SKILL.md from the template
make models       # copy models/dual-model.json into the two dual-model-* skill folders
make test         # every skill's tests; fakes stand in for claude/gh/curl/codex, so no network or paid calls
make lint         # shellcheck (warnings and errors) over every shell script
```

CI (`.github/workflows/tests.yml`) runs `make test` and `make lint` on every
pull request, and checks that generated fixtures match their generators.

Codex is opt-in (this repo's own skills only, separate target):

```sh
make install-codex / status-codex / uninstall-codex   # ~/.codex/skills
```

`oss-lab` needs one extra step beyond the symlink, because it also installs
a launchd job. It targets the personal identity only:

```sh
make install-oss-lab   # link into ~/.claude/skills + install/load the hourly job
```

It copies `dev.nsega.oss-scout.plist` into `~/Library/LaunchAgents/` (launchd
dislikes symlinked plists) with the repo path rewritten to your checkout,
reloads it only when the content changed, and loads it only when the job is
not already loaded. State and secrets live outside this repo, under
`$OSS_LAB_STATE_DIR`.

Everything is overridable for testing or other setups:

```sh
CLAUDE_SKILLS_DIRS="/tmp/a /tmp/b" make install
UPSTREAM_REPO=/tmp/up UPSTREAM_SKILLS="foo bar" make install
CODEX_SKILLS_DIR=/tmp/t make install-codex
```

### Safety guarantees (`scripts/link.sh`)

- **Per-folder symlinks only**: never a single top-level symlink.
- **Never clobbers** an existing non-symlink (or a foreign symlink) in the
  target dir: it warns and skips.
- **Idempotent**: re-running `install` is a no-op (`ok`) for correct links,
  and repoints (`fixed`) stale links that already point into the source repo.
- `uninstall` removes **only** symlinks pointing into the given source repo.
- A missing source repo (e.g. the upstream mirror) is a warn-and-skip no-op,
  so optional sources don't break `make install` on other machines.
- `status` also lists `unmanaged` entries: anything in a target dir that no
  configured source owns (tool-installed skills such as those in
  `~/.agents/skills`, hand-made local skill dirs, foreign symlinks), and
  flags owned links as `dangling` when their skill no longer exists in the
  source. Report-only; nothing is modified.

## Adding a skill

Write the SKILL.md as a small spec: scope, goal, constraints with their
reasons, and which rule wins when two collide. See
[docs/skill-spec.md](docs/skill-spec.md).

```sh
make new name=foo
$EDITOR skills/foo/SKILL.md     # fill in the description + body
make install                    # link it live
git add skills/foo && git commit -m "feat(foo): add foo skill"
```

To pull in another upstream skill, add its name to `UPSTREAM_SKILLS` in the
Makefile and re-run `make install`.

## License

[MIT](LICENSE): use these skills in your projects, teams, and tools.
