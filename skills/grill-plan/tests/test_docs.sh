#!/usr/bin/env bash
set -euo pipefail
# Zero-token checks on grill-plan's SKILL.md: the user-invoked flag, the round
# format, the look-up and confirm rules, the two standing questions, the
# routing line, the house style and the length cap.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../SKILL.md"
MAX_LINES=75
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1" >&2; }
# has TEXT: SKILL.md holds TEXT (fixed string, any case). A missing file is a plain miss.
has() { grep -qiF -- "$1" "$SKILL" 2>/dev/null; }
# frontmatter FILE: the lines between the opening --- and the next ---.
# Nothing when the file does not open with ---, or is missing.
frontmatter() { awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1" 2>/dev/null; }
# flagged FILE: the user-invoked flag sits in FILE's frontmatter, not just anywhere.
flagged() { frontmatter "$1" | grep -qx "disable-model-invocation: true"; }

[ -f "$SKILL" ] && ok || bad "SKILL.md missing"

# frontmatter: user-invoked only
grep -qx "name: grill-plan" "$SKILL" 2>/dev/null && ok || bad "frontmatter name wrong"
flagged "$SKILL" && ok || bad "not user-invoked (disable-model-invocation: true in the frontmatter)"

# mutation: the flag only in the body must not count, or a skill could turn
# model-invoked while this suite stays green.
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test_grill_plan_docs.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
printf '%s\n' '---' 'name: grill-plan' 'description: x' '---' 'disable-model-invocation: true' > "$TMP/body.md"
printf '%s\n' '---' 'name: grill-plan' 'disable-model-invocation: true' 'description: x' '---' > "$TMP/front.md"
! flagged "$TMP/body.md" && ok || bad "flag in the body only was taken as user-invoked"
flagged "$TMP/front.md"  && ok || bad "flag in the frontmatter was not found"

# the round format
has "## Rounds"                  && ok || bad "missing the Rounds section"
has "frontier"                   && ok || bad "round format: no frontier"
has "numbered"                   && ok || bad "round format: questions not numbered"
has "recommended answer"         && ok || bad "round format: no recommended answer"
has 'so that "yes" accepts it'   && ok || bad 'round format: "yes" does not accept the recommendation'
has "at most 5 questions per round" && ok || bad "round format: no cap on round size"

# facts are looked up, decisions are asked
has "never ask the user for a fact" && ok || bad "missing the look-up rule"

# do not act until confirmed
has "until the user confirms the plan" && ok || bad "missing the do-not-act-until-confirmed rule"

# the two standing questions
has "## Two standing questions" && ok || bad "missing the standing questions"
has "caller"                    && ok || bad "standing question: no caller usage"
has "assuming"                  && ok || bad "standing question: no assumptions"

# empty input, and the closing summary
has "no plan"                     && ok || bad "empty input (no plan given) not covered"
has "summary of the decisions"    && ok || bad "missing the closing summary"

# routing: the debate skill argues between models, this one questions the user
has "/dual-model-debate"          && ok || bad "routing line does not name /dual-model-debate"
has "questions the user"          && ok || bad "routing line does not say this skill questions the user"

# house style and the limit
if [ -f "$SKILL" ]; then
  ! grep -q "—" "$SKILL" && ok || bad "SKILL.md contains an em dash"
  n="$(wc -l < "$SKILL" | tr -d ' ')"
  [ "$n" -le "$MAX_LINES" ] && ok || bad "SKILL.md is $n lines, over the $MAX_LINES cap"
fi

echo "docs: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
