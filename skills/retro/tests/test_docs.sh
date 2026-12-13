#!/usr/bin/env bash
set -euo pipefail
# Zero-token checks on retro's SKILL.md: the user-invoked flag, the seven
# areas with their "Use when" lines, the severity order, the check-over-rule
# principle, the suggest-only rule and its --fix ban, the friction-log routing
# line, the transcript scope and identity rules, the steering-text pointer, the
# empty and not-found cases, the house style and the length cap.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../SKILL.md"
MAX_LINES=50
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1" >&2; }
# has TEXT: SKILL.md holds TEXT (fixed string, any case). A missing file is a plain miss.
has() { grep -qiF -- "$1" "$SKILL" 2>/dev/null; }
# line_has A B: one line of SKILL.md holds both A and B (fixed strings, any case).
line_has() {
  awk -v a="$1" -v b="$2" '
    index(tolower($0), tolower(a)) && index(tolower($0), tolower(b)) { found = 1 }
    END { exit !found }' "$SKILL" 2>/dev/null
}
# frontmatter FILE: the lines between the opening --- and the next ---.
# Nothing when the file does not open with ---, or is missing.
frontmatter() { awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1" 2>/dev/null; }
# flagged FILE: the user-invoked flag sits in FILE's frontmatter, not just anywhere.
flagged() { frontmatter "$1" | grep -qx "disable-model-invocation: true"; }

[ -f "$SKILL" ] && ok || bad "SKILL.md missing"

# frontmatter: user-invoked only (tests/test_frontmatter.sh checks the name)
flagged "$SKILL" && ok || bad "not user-invoked (disable-model-invocation: true in the frontmatter)"

# mutation: the flag only in the body must not count, or a skill could turn
# model-invoked while this suite stays green.
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test_retro_docs.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
printf '%s\n' '---' 'name: retro' 'description: x' '---' 'disable-model-invocation: true' > "$TMP/body.md"
printf '%s\n' '---' 'name: retro' 'disable-model-invocation: true' 'description: x' '---' > "$TMP/front.md"
! flagged "$TMP/body.md" && ok || bad "flag in the body only was taken as user-invoked"
flagged "$TMP/front.md"  && ok || bad "flag in the frontmatter was not found"

# the seven areas, each named in bold with its own "Use when" on the same line
for area in "Navigation" "Automated checks" "Coding standards" \
            "Always-loaded instruction files" "Tool cost" \
            "Rules that change nothing" "Access to information"; do
  line_has "**$area**" "Use when" && ok || bad "area \"$area\" missing, or has no \"Use when\" on its line"
done
has "most severe first" && ok || bad "suggestions are not ordered by severity"

# check over rule: mechanical slips get a check, judgement calls keep a rule,
# and an existing check is looked for first
has "deterministic check" && ok || bad "check-over-rule: no deterministic check"
has "judgement call"      && ok || bad "check-over-rule: no judgement-call exception"
has "unwired or broken"   && ok || bad "check-over-rule: does not look for an unwired or broken check first"

# suggest only, change nothing
has "suggests only"               && ok || bad "missing the suggest-only rule"
has "edits no file"               && ok || bad "suggest-only rule does not say it edits no file"
has "nothing that changes state"  && ok || bad "suggest-only rule does not forbid state changes"
# the words above can stay while a fixer is let back in, so pin the ban itself
has 'No `--fix`, no install'      && ok || bad "suggest-only rule does not forbid --fix and installs"

# routing: delegable work goes to the friction log, which the user runs
line_has "/friction-log" "tell the user to run" && ok || bad "routing line does not tell the user to run /friction-log"

# transcript scope: current session by default, this project only, never the work identity
has "By default, review the current session" && ok || bad "scope: current session is not the default"
has "never glob across projects"   && ok || bad "scope: cross-project glob not ruled out"
# an added line can bring a glob back while the ban above still reads fine
! has "projects/*"                 && ok || bad "scope: a glob over ~/.claude/projects/"
# shellcheck disable=SC2088  # the literal "~/.claude-work" is the text searched for
line_has "~/.claude-work" "never"  && ok || bad "scope: ~/.claude-work not named as off limits"
# the identity is checked, not assumed, and before any log is read: under
# another config dir, a named session would otherwise be looked up in the
# personal identity's folder. Only the default folder counts as personal,
# and another identity gets the current session and nothing else.
has 'Before reading any log, run `printenv CLAUDE_CONFIG_DIR`' && ok || bad "scope: no read-only check of which identity is running, before any log is read"
has 'Unset or `$HOME/.claude` is the personal identity' && ok || bad "scope: the personal identity is not just an unset or default CLAUDE_CONFIG_DIR"
! line_has "personal identity" ".claude-work" && ok || bad "scope: the work folder is counted as the personal identity"
line_has "CLAUDE_CONFIG_DIR" "current session only" && ok || bad "scope: another identity is not held to the current session"
line_has "CLAUDE_CONFIG_DIR" "named session cannot be read" && ok || bad "scope: another identity may still read a named session"

# steering text follows this repo's spec
has "docs/skill-spec.md" && ok || bad "no pointer to docs/skill-spec.md"

# empty input and the error path
has "nothing to suggest"       && ok || bad "empty result (nothing to suggest) not covered"
has "do not widen the search"  && ok || bad "named session not found: search not held to this project"

# house style and the limit
if [ -f "$SKILL" ]; then
  ! grep -q "—" "$SKILL" && ok || bad "SKILL.md contains an em dash"
  n="$(wc -l < "$SKILL" | tr -d ' ')"
  [ "$n" -le "$MAX_LINES" ] && ok || bad "SKILL.md is $n lines, over the $MAX_LINES cap"
fi

echo "docs: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
