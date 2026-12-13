#!/usr/bin/env bash
set -euo pipefail
# Zero-token checks that pr-review's SKILL.md and pr-review-report's reviewer
# prompt state the same "needs human check" rule in the same words: name the
# command tried and why it could not run, never hand over a check you could
# run, and call a check that did not run "inconclusive". Plus: no em dash.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS="$(cd "$HERE/../.." && pwd)"
FILES=(
  "$SKILLS/pr-review/SKILL.md"
  "$SKILLS/pr-review-report/references/reviewer-prompt.md"
)
RULE=(
  'a "needs human check" item names the command you tried and why it could not run'
  'never hand the human a check you could have run'
  'a check that did not run is "inconclusive", never a pass'
)
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1" >&2; }
# has FILE TEXT: FILE holds TEXT (fixed string, any case). Runs of spaces and
# newlines count as one space, so a sentence matches however the file wraps
# it. A missing file is a plain miss.
has() { { tr -s ' \n' ' ' < "$1"; } 2>/dev/null | grep -iF -- "$2" > /dev/null; }

for f in "${FILES[@]}"; do
  name="${f#"$SKILLS"/}"
  [ -f "$f" ] && ok || bad "$name missing"
  for s in "${RULE[@]}"; do
    has "$f" "$s" && ok || bad "$name lacks: $s"
  done
  ! grep -q "—" "$f" 2>/dev/null && ok || bad "$name contains an em dash"
done

# mutation: a rule sentence wrapped across lines still matches. A file that
# only says "inconclusive" does not, so this suite asks for more than a grep
# for the word. An empty or missing file does not either.
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test_pr_review_docs.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
printf '%s\n' '- A "needs human' '  check" item names the command you tried' '  and why it could not run.' > "$TMP/wrapped.md"
printf '%s\n' 'If a check is inconclusive, write "Needs human check".' > "$TMP/word.md"
: > "$TMP/empty.md"
has "$TMP/wrapped.md" "${RULE[0]}"   && ok || bad "a rule sentence wrapped across lines was not found"
! has "$TMP/word.md" "${RULE[2]}"    && ok || bad 'a file with only the word "inconclusive" passed'
! has "$TMP/empty.md" "${RULE[0]}"   && ok || bad "an empty file passed"
! has "$TMP/missing.md" "${RULE[0]}" && ok || bad "a missing file passed"

echo "pr-review docs: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
