#!/bin/sh
# Trigger eval: does each prompt invoke (or not invoke) the target skill/agent?
# Runs `claude -p` in plan mode inside an empty scratch git repo, so nothing in
# this repository is touched. Costs real tokens: cap with --budget.
#
# Usage: evals/run-triggers.sh <cases/target.json> [--k N] [--budget USD] [--model M]
#   --k N        runs per prompt (default 1); a prompt passes only if all N pass (pass^k)
#   --budget USD max spend per run (default 0.30)
#   --model M    model to test (default: the CLI default)
#
# Output: one PASS/FAIL line per prompt, then a SUMMARY line. Transcripts are
# kept under $TMPDIR/ai-setup-evals/<target>/ for reading. ERROR lines are runs
# that failed or hit the budget (infra, not a trigger result). Exit 1 on any
# FAIL or ERROR.
set -eu

[ $# -ge 1 ] || { sed -n '2,15p' "$0"; exit 1; }
CASES=$1; shift
K=1; BUDGET=0.30; MODEL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --k) K=$2; shift 2 ;;
    --budget) BUDGET=$2; shift 2 ;;
    --model) MODEL=$2; shift 2 ;;
    *) echo "ERROR: unknown option: $1" >&2; exit 1 ;;
  esac
done

for cmd in claude jq git; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: $cmd not installed" >&2; exit 1; }
done
[ -f "$CASES" ] || { echo "ERROR: no such file: $CASES" >&2; exit 1; }

TARGET=$(jq -r '.target' "$CASES")
KIND=$(jq -r '.kind' "$CASES")
OUT="${TMPDIR:-/tmp}/ai-setup-evals/$TARGET"
mkdir -p "$OUT"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/ai-setup-eval-repo.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
git -C "$WORK" init -q

# invoked <transcript>: prints "yes" if the target skill/agent was invoked.
invoked() {
  jq -r --arg t "$TARGET" --arg k "$KIND" '
    select(.type == "assistant") | .message.content[]? | select(.type == "tool_use")
    | select(
        ($k == "skill" and .name == "Skill" and ((.input.skill // "") | test("(^|:)" + $t + "$")))
        or ($k == "agent" and (.name == "Agent" or .name == "Task") and (.input.subagent_type // "") == $t)
      ) | "yes"' "$1" 2>/dev/null | head -n 1
}

run_set() { # run_set <jq array path> <expect yes|no>
  jq -r "$1[]" "$CASES" | while IFS= read -r prompt; do
    ok=1
    infra=0
    i=1
    while [ "$i" -le "$K" ]; do
      log="$OUT/$(printf '%s' "$prompt" | cksum | cut -d' ' -f1)-$i.jsonl"
      # shellcheck disable=SC2086
      (cd "$WORK" && claude -p "$prompt" --output-format stream-json --verbose \
        --permission-mode plan --max-budget-usd "$BUDGET" ${MODEL:+--model "$MODEL"} \
        </dev/null >"$log" 2>&1) || true
      if ! jq -e 'select(.type == "result") | .is_error == false' "$log" >/dev/null 2>&1; then
        infra=1
      fi
      got=$(invoked "$log")
      if { [ "$2" = yes ] && [ "$got" != yes ]; } || { [ "$2" = no ] && [ "$got" = yes ]; }; then ok=0; fi
      i=$((i + 1))
    done
    if [ "$infra" -eq 1 ]; then
      printf 'ERROR: [%s] %s (run failed or hit the budget; not a trigger result: %s)\n' "$2" "$prompt" "$log"
    elif [ "$ok" -eq 1 ]; then
      printf 'PASS: [%s] %s\n' "$2" "$prompt"
    else
      printf 'FAIL: [%s] %s (transcripts: %s)\n' "$2" "$prompt" "$log"
    fi
  done
}

{
  run_set '.trigger' yes
  run_set '.non_trigger' no
} | tee "$OUT/results.txt"

pass=$(grep -c '^PASS' "$OUT/results.txt" || true)
fail=$(grep -c '^FAIL' "$OUT/results.txt" || true)
errs=$(grep -c '^ERROR' "$OUT/results.txt" || true)
printf 'SUMMARY: %s: %s passed, %s failed, %s run error(s) (k=%s)\n' "$TARGET" "$pass" "$fail" "$errs" "$K"
[ "$fail" -eq 0 ] && [ "$errs" -eq 0 ]
