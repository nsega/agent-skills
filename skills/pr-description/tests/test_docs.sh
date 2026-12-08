#!/usr/bin/env bash
set -euo pipefail
# Zero-token checks for the pr-description skill: the rules SKILL.md must
# state, and the body shape it asks for, proved on a synthetic fixture and on
# throwaway bodies that must fail (empty, the error path, the line limit).
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../SKILL.md"
FIXTURE="$HERE/fixtures/pr-body.md"
STYLE="$HERE/../../proofread-english/scripts/check_style.py"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test_pr_description.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1" >&2; }
# lineof TEXT FILE: number of the first line that is exactly TEXT, or nothing.
lineof() { { grep -n -x -F -- "$1" "$2" || true; } | head -1 | cut -d: -f1; }

# check_body FILE: 0 when FILE has the PR body shape, else 1 with the reason
# on stdout. Headings that are present come in order (empty ones may be
# dropped), the last non-empty line is the merge-risk line, at most 25 lines,
# and no attribution footer or session link.
check_body() {
  local f="$1" n prev=0 h line last
  [ -s "$f" ] || { echo "empty body"; return 1; }
  n="$(wc -l < "$f" | tr -d ' ')"
  [ "$n" -le 25 ] || { echo "$n lines, over 25"; return 1; }
  for h in "## Why" "## What" "## Verification"; do
    line="$(lineof "$h" "$f")"
    [ -z "$line" ] && continue
    [ "$line" -gt "$prev" ] || { echo "$h out of order"; return 1; }
    prev="$line"
  done
  [ "$prev" -gt 0 ] || { echo "no Why, What or Verification heading"; return 1; }
  last="$({ grep -v '^[[:space:]]*$' "$f" || true; } | tail -1)"
  grep -qE '^Merge risk: (one|two)-way door, blast radius: [^ ]+$' <<<"$last" \
    || { echo "last line is not the merge-risk line"; return 1; }
  if grep -qiE 'generated with|claude\.ai/code|claude-session' "$f"; then
    echo "attribution footer or session link"; return 1
  fi
}

# 1: SKILL.md states the rules.
if [ -f "$SKILL" ]; then ok; else bad "SKILL.md missing"; SKILL="$TMP/none.md"; : > "$SKILL"; fi
FRONT="$(awk 'NR==1 && $0=="---" {on=1; next} on && $0=="---" {exit} on' "$SKILL")"
grep -q "^name: pr-description$" <<<"$FRONT"           && ok || bad "frontmatter name wrong"
! grep -q "^disable-model-invocation: true" <<<"$FRONT" && ok || bad "must be model-invoked"
grep -qi "PR body\|PR description" <<<"$FRONT"          && ok || bad "description lacks PR body/description trigger"
grep -q "proofread-english" <<<"$FRONT"                 && ok || bad "description lacks near miss proofread-english"
grep -q "pr-review" <<<"$FRONT"                         && ok || bad "description lacks near miss pr-review"
why="$(lineof '## Why' "$SKILL")"
what="$(lineof '## What' "$SKILL")"
ver="$(lineof '## Verification' "$SKILL")"
[ -n "$why" ] && [ -n "$what" ] && [ -n "$ver" ] && ok || bad "template lacks Why/What/Verification"
[ -n "$why" ] && [ -n "$what" ] && [ -n "$ver" ] && [ "$why" -lt "$what" ] && [ "$what" -lt "$ver" ] \
  && ok || bad "template headings out of order"
grep -q "^Merge risk: two-way door, blast radius: <one word>$" "$SKILL" && ok || bad "no merge-risk line in template"
grep -qi "one-way door" "$SKILL"                         && ok || bad "one-way door not explained"
grep -q "25 lines" "$SKILL"                              && ok || bad "no 25-line cap"
grep -qi "drop.*empty" "$SKILL"                          && ok || bad "no rule to drop empty headings"
grep -qi "before.*after" "$SKILL"                        && ok || bad "no before/after evidence rule"
grep -qi "never.*Generated with" "$SKILL"                && ok || bad "no never-Generated-with rule"
grep -qi "session URL" "$SKILL"                          && ok || bad "no session URL rule"
grep -q "Claude-Session" "$SKILL"                        && ok || bad "no Claude-Session rule"
grep -qi "issue URL.*code" "$SKILL"                      && ok || bad "no issue-URLs-in-code rule"
grep -qi "PR template" "$SKILL"                          && ok || bad "no repo PR template rule"
grep -qi "upstream.*polic" "$SKILL"                      && ok || bad "no upstream AI/attribution policy rule"
! grep -q "—" "$SKILL" && ok || bad "SKILL.md contains an em dash"

# 2: the synthetic fixture has the shape and passes the house style checker.
[ -f "$FIXTURE" ] && ok || bad "fixture missing"
if [ -f "$FIXTURE" ]; then
  ! grep -q "—" "$FIXTURE" && ok || bad "fixture contains an em dash"
  out="$(check_body "$FIXTURE")" && ok || bad "fixture rejected: $out"
  if ! command -v python3 >/dev/null 2>&1; then
    echo "SKIP: python3 not found, check_style.py not run"
  elif [ ! -f "$STYLE" ]; then
    echo "SKIP: $STYLE not found, check_style.py not run"
  else
    out="$(python3 "$STYLE" "$FIXTURE")" && ok || bad "fixture breaks the house style: $out"
  fi
fi

# 3: the edges. Each throwaway body must be rejected for its own reason.
# body N: a valid body with N bullets under What (8 + N lines in all).
body() {
  printf '## Why\n\nCache lookups missed after a restart.\n## What\n'
  local i; for ((i = 1; i <= $1; i++)); do printf -- '- change %s\n' "$i"; done
  printf '## Verification\n- `make test`: 12 passed\n\nMerge risk: two-way door, blast radius: cache\n'
}
expect_reject() { # FILE REASON
  local out
  if out="$(check_body "$1")"; then bad "accepted: $2"
  elif grep -qF -- "$2" <<<"$out"; then ok
  else bad "rejected for the wrong reason, wanted \"$2\": $out"; fi
}
: > "$TMP/empty.md"
expect_reject "$TMP/empty.md" "empty body"
body 2 > "$TMP/generated.md"; printf '\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n' >> "$TMP/generated.md"
expect_reject "$TMP/generated.md" "merge-risk line"
{ printf 'Claude-Session: https://claude.ai/code/session_x\n'; body 2; } > "$TMP/session.md"
expect_reject "$TMP/session.md" "attribution footer or session link"
printf '## What\n- one\n## Why\nBecause.\n\nMerge risk: two-way door, blast radius: docs\n' > "$TMP/order.md"
expect_reject "$TMP/order.md" "## What out of order"
body 17 > "$TMP/at25.md"
out="$(check_body "$TMP/at25.md")" && ok || bad "25-line body rejected: $out"
body 18 > "$TMP/over25.md"
expect_reject "$TMP/over25.md" "26 lines, over 25"

echo "docs: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
