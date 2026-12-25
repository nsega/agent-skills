#!/usr/bin/env bash
# Pins the rubric: the same axes and weights wherever they are written, the
# order of the area bands, and what the runner does with typical scores.
# shellcheck disable=SC2015,SC1091
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/helpers.sh"
SKILL="$HERE/.."
source "$SKILL/scripts/lib.sh"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# --- axes and weights ----------------------------------------------------
WANT="$(jq -cS . <<<"$OSS_LAB_WEIGHTS")"
jq -e 'keys == ["consistency", "feasibility", "okr_alignment"] and (add * 10 | round) == 10' <<<"$WANT" >/dev/null \
  && ok || bad "weights: lib.sh must hold the three axes, adding up to 1, got $WANT"

same() { [ "$2" = "$WANT" ] && ok || bad "weights: $1 has $2, lib.sh has $WANT"; }
pairs() { jq -cSRn '[inputs | split(" ") | {(.[0]): (.[1] | tonumber)}] | add'; }
same prompt.md "$(sed -nE 's/^\*\*([a-z_]+) \(weight ([0-9.]+)\)\*\*.*/\1 \2/p' "$SKILL/prompt.md" | pairs)"
same SKILL.md "$(sed -nE 's/^\| ([a-z_]+) \| ([0-9.]+) \|.*/\1 \2/p' "$SKILL/SKILL.md" | pairs)"
same grade.jq "$(jq -ncS "$(sed -nE 's/^def W: (.*);$/\1/p' "$SKILL/evals/grade.jq")")"
same build_evals.py "$(sed -nE 's/^W = //p' "$SKILL/evals/build_evals.py" | jq -cS .)"

# Every issue in the evals has a band for each axis, a total range those bands
# give, and a route that range can reach.
jq -e --argjson w "$WANT" '
    [ .evals[].assertions | map(select(.issue)) | group_by(.issue)[]
      | (map(select(.type == "band") | {(.axis): .}) | add) as $b
      | (map({(.type): .}) | add) as $a
      | def total($end): [$w | to_entries[] | .value * $b[.key][$end]] | add;
        ($b | keys) == ($w | keys)
        and (total("min") - $a.total_range.min | fabs) < 0.01
        and (total("max") - $a.total_range.max | fabs) < 0.01
        and (if $a.route.equals == "todoist" then $a.total_range.min >= 7
             elif $a.route.equals == "drop" and $a.claimed_by.equals == null then $a.total_range.max < 5
             else true end) ] | length > 0 and all' "$SKILL/evals/evals.json" >/dev/null \
  && ok || bad "evals.json: a case does not follow the rubric (run build_evals.py after a change)"

# The example reply in the prompt follows the same rubric.
sed -n '/^```json$/,/^```$/p' "$SKILL/prompt.md" | sed '/^```/d' | jq -e --argjson w "$WANT" '
    (.scores | keys) == ($w | keys)
    and ((.scores as $s | [$w | to_entries[] | .value * $s[.key]] | add) - .weighted_total | fabs) < 0.05' >/dev/null \
  && ok || bad "prompt.md: the example reply does not follow the rubric"

# --- prompt text ---------------------------------------------------------
# One line per area band, then the lower bound of the first band naming $1.
AREAS="$(awk '/^\*\*/ {on = /^\*\*consistency/; next} /^## / {on = 0}
              on && /^- / {printf "\n"} on {printf "%s ", $0}' "$SKILL/prompt.md")"
low() { sed -nE "/$1/{s/^- \*\*([0-9]+).*/\1/p;q;}" <<<"$AREAS"; }
got="$(low TAS) $(low LeaderWorkerSet) $(low 'labels in metrics') $(low 'rest of kueue') $(low tooling)"
[ "$got" = "9 7 5 2 0" ] && ok \
  || bad "areas: TAS, integrations, neighbours, other kueue, tooling must start at 9 7 5 2 0, got: $got"

[ "$(low 'admission checks')" = 2 ] && ok || bad "areas: provisioning and other admission checks belong to 2-4"

# The tie-break for issues that fit several areas.
FLAT="$(tr '\n' ' ' < "$SKILL/prompt.md")"
for rule in "own webhook, defaulting or MultiKueue adapter counts as that integration" \
            "a new test counts as the area it tests" \
            "CI, kueuectl, KueueViz and the website stay at 0-1, whatever area they show or run" \
            "a bug or a feature fits several areas, take the one where the wrong behaviour is, or the highest band" \
            "a cleanup or a flake does, take the lowest band, even when it is also labelled a bug"; do
  grep -qF "$rule" <<<"$FLAT" && ok || bad "areas: prompt.md lacks the tie-break '$rule'"
done

grep -nE 'v[0-9]+\.[0-9]|[0-9]\.[0-9]{2}|release-[0-9]|[Ff]reeze' "$SKILL/prompt.md" >&2 \
  && bad "prompt.md must not name a release: it goes stale" || ok

# --- through the runner --------------------------------------------------
# The model's totals and routes are wrong on purpose: only the runner's own
# total can sort these. TAS bug at its lowest (7.8), flake at its highest
# (6.5), an issue outside kueue at its highest (4.6).
MOCKBIN="$WORK/bin"; build_mockbin "$MOCKBIN"
STATE="$WORK/state"; MOCK_LOG="$WORK/log"; mkdir -p "$MOCK_LOG"; build_state "$STATE"
date +%s > "$STATE/last_reeval"
for n in 21 22 23; do
  echo '{"number":'"$n"',"title":"t","assignees":[],"labels":[],"comments":0,"created_at":"x","html_url":"u","body":"b"}'
done > "$WORK/raw.jsonl"
reply() {  # <issue> <nomination> <area> <merge> <reported total> <reported route>
  printf '{"issue":"%s","scores":{"okr_alignment":%s,"consistency":%s,"feasibility":%s},"weighted_total":%s,"route":"%s"}\n' "$@"
}
{ reply kubernetes-sigs/kueue#21 9 9 6 5.5 queue
  reply kubernetes-sigs/kueue#22 5 10 5 9.0 todoist
  reply kubernetes/kubernetes#23 2 0 10 9.0 todoist; } > "$WORK/out"
rc=0; out="$(env PATH="$MOCKBIN:$PATH" OSS_LAB_STATE_DIR="$STATE" CLAUDE_CONFIG_DIR="$HOME/.claude" \
  MOCK_LOG="$MOCK_LOG" MOCK_CLAUDE_OUT="$WORK/out" MOCK_FETCH="$WORK/raw.jsonl" MOCK_WIP=0 \
  "$SKILL/scripts/run-scout.sh" 2>&1)" || rc=$?
[ "$rc" -eq 0 ] && ok || bad "runner: the run should complete (rc=$rc): $out"
posts="$(cat "$MOCK_LOG/todoist_posts" 2>/dev/null || true)"
[ "$(grep -o 'Contribute: \[[^]]*\]' <<<"$posts")" = 'Contribute: [kubernetes-sigs/kueue#21]' ] \
  && ok || bad "runner: only the TAS bug with a stated cause becomes a task, got: $posts"
jq -e 'map([.issue, .weighted_total]) == [["kubernetes-sigs/kueue#22", 6.5]]' "$STATE/queue.json" >/dev/null \
  && ok || bad "runner: only the flake with no root cause is queued, at 6.5, got: $(cat "$STATE/queue.json")"

summary "rubric"
