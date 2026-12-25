#!/usr/bin/env bash
# Every scored issue leaves one line in scores.jsonl, with the route it really
# took, and a record that cannot be written changes nothing else.
# shellcheck disable=SC2015,SC1091
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/helpers.sh"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
MOCKBIN="$WORK/bin"; build_mockbin "$MOCKBIN"
for n in 1 2 3 4; do
  echo '{"number":'"$n"',"title":"t","assignees":[],"labels":[],"comments":0,"created_at":"x","html_url":"u","body":"b"}'
done > "$WORK/raw.jsonl"

scored() {  # <n> <nomination> <area> <merge>
  printf '{"issue":"kubernetes-sigs/kueue#%s","scores":{"okr_alignment":%s,"consistency":%s,"feasibility":%s},"weighted_total":1,"route":"queue"}\n' "$@"
}
{ scored 1 9 9 9; scored 2 9 9 8; scored 3 5 7 5; scored 4 3 1 3; } > "$WORK/out"

new_state() { STATE="$WORK/$1"; MOCK_LOG="$WORK/$1.log"; mkdir -p "$MOCK_LOG"; build_state "$STATE"; }
run() {  # <script> <active tasks>
  rc=0; out="$(env PATH="$MOCKBIN:$PATH" OSS_LAB_STATE_DIR="$STATE" CLAUDE_CONFIG_DIR="$HOME/.claude" OSS_LAB_WIP_CAP=1 \
    MOCK_LOG="$MOCK_LOG" MOCK_CLAUDE_OUT="$WORK/out" MOCK_FETCH="$WORK/raw.jsonl" MOCK_WIP="$2" \
    "$HERE/../scripts/$1" 2>&1)" || rc=$?
}
record() { jq -c '[.issue, .okr_alignment, .consistency, .feasibility, .total, .route]' "$STATE/scores.jsonl"; }

# 1: hourly. One slot: a task, one pushed to the queue by the cap, a queued
# issue and a dropped one.
new_state hourly; date +%s > "$STATE/last_reeval"
run run-scout.sh 0
[ "$rc" -eq 0 ] && ok || bad "hourly: the run should complete (rc=$rc): $out"
want='["kubernetes-sigs/kueue#1",9,9,9,9,"todoist"]
["kubernetes-sigs/kueue#2",9,9,8,8.6,"queue"]
["kubernetes-sigs/kueue#3",5,7,5,5.6,"queue"]
["kubernetes-sigs/kueue#4",3,1,3,2.4,"drop"]'
[ "$(record)" = "$want" ] && ok || bad "hourly: one line per scored issue, got: $(record)"
jq -se 'all(.[]; .time | fromdateiso8601 > 0)' "$STATE/scores.jsonl" >/dev/null && ok || bad "hourly: each line carries a UTC time"

# 2: weekly. The file grows: one promoted, one kept, one dropped after two low
# scores. #1 is not in the queue, so its score is not acted on or recorded.
echo '[{"issue":"kubernetes-sigs/kueue#2","weighted_total":8.6,"route":"queue"},
       {"issue":"kubernetes-sigs/kueue#3","weighted_total":5.6,"route":"queue"},
       {"issue":"kubernetes-sigs/kueue#4","weighted_total":2.4,"route":"queue"}]' > "$STATE/queue.json"
run run-reeval.sh 0
[ "$rc" -eq 0 ] && ok || bad "weekly: the pass should complete (rc=$rc): $out"
[ "$(record | tail -n +5 | jq -c '[.[0], .[5]]' | sort)" = '["kubernetes-sigs/kueue#2","todoist"]
["kubernetes-sigs/kueue#3","queue"]
["kubernetes-sigs/kueue#4","drop"]' ] && ok || bad "weekly: one more line per queued issue, got: $(record)"

# 3: scores.jsonl cannot be written (a folder is in its place): same tasks,
# same queue, exit 0, and one warning.
new_state blocked; date +%s > "$STATE/last_reeval"; mkdir "$STATE/scores.jsonl"
run run-scout.sh 0
[ "$rc" -eq 0 ] && ok || bad "blocked: the run must not fail (rc=$rc): $out"
[ "$(grep -c 'Contribute:' "$MOCK_LOG/todoist_posts")" -eq 1 ] && grep -q 'kueue#1\]' "$MOCK_LOG/todoist_posts" \
  && ok || bad "blocked: the task must not change"
jq -e 'map(.issue) == ["kubernetes-sigs/kueue#2", "kubernetes-sigs/kueue#3"]' "$STATE/queue.json" >/dev/null \
  && ok || bad "blocked: the queue must not change, got: $(cat "$STATE/queue.json")"
jq -e 'length == 4' "$STATE/seen.json" >/dev/null && ok || bad "blocked: seen.json must not change, got: $(cat "$STATE/seen.json")"
grep -q 'warn: could not record' <<<"$out" && ok || bad "blocked: the log should say so, got: $out"

run run-reeval.sh 1
[ "$rc" -eq 0 ] && ok || bad "blocked weekly: the pass must not fail (rc=$rc): $out"

# 4: an earlier write was cut short. The half line is closed first, so every new
# line can be read, and no empty lines appear.
new_state cut; date +%s > "$STATE/last_reeval"; printf '{"time":"2026-12-2' > "$STATE/scores.jsonl"
run run-scout.sh 0
[ "$rc" -eq 0 ] && ok || bad "cut: the run should complete (rc=$rc): $out"
got="$(jq -nRc '[inputs | fromjson? | .issue | sub(".*#"; "")]' "$STATE/scores.jsonl")"
[ "$got" = '["1","2","3","4"]' ] && ok || bad "cut: all four new lines must be readable, got: $got"
[ "$(wc -l < "$STATE/scores.jsonl" | tr -d ' ')" -eq 5 ] && ok || bad "cut: want the half line and four more, got: $(cat "$STATE/scores.jsonl")"

summary "score record"
