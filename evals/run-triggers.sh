#!/bin/sh
# Trigger eval: does each prompt invoke (or not invoke) the target skill/agent?
# Runs `claude -p` in plan mode inside a scratch git repo, so nothing in this
# repository is touched. The repo has a commit, an `origin` remote, TODO.md and
# ROADMAP.md, and `gh` is a stub with canned issues, so the model finds what the
# prompts talk about instead of stopping at an empty environment before it
# considers the skill. Costs real tokens: cap with --budget.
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
BIN=$(mktemp -d "${TMPDIR:-/tmp}/ai-setup-eval-bin.XXXXXX")
trap 'rm -rf "$WORK" "$BIN"' EXIT

# Scratch repo: one commit, a remote, and the task files some prompts mention.
git -C "$WORK" init -q -b main
git -C "$WORK" remote add origin https://github.com/acme/api.git
printf '# api\n\nA small HTTP API.\n' >"$WORK/README.md"
printf '# TODO\n\n- [ ] Add rate limiting\n- [ ] Document the error format\n- [x] Set up CI\n' >"$WORK/TODO.md"
printf '# Roadmap\n\n## Phase 1\n- [x] Skeleton\n\n## Phase 2\n- [ ] Auth middleware\n- [ ] Pagination\n' >"$WORK/ROADMAP.md"
git -C "$WORK" add -A
git -C "$WORK" -c user.name=eval -c user.email=eval@example.com commit -q -m "initial commit"

# Stub `gh`: canned answers for the read-only calls a prompt would trigger, so
# no network or login is needed. Anything else fails like an unreachable API.
cat >"$BIN/gh" <<'STUB'
#!/bin/sh
issue() { printf '{"number":%s,"title":"Issue %s","state":"OPEN","body":"Details for issue %s.","labels":[{"name":"bug"}],"milestone":{"number":4,"title":"v1.0"},"url":"https://github.com/acme/api/issues/%s"}' "$1" "$1" "$1" "$1"; }
case "$1 $2" in
  "issue view") issue "$3"; echo ;;
  "issue list") printf '['; issue 12; printf ','; issue 13; printf ','; issue 15; printf ']\n' ;;
  "pr list") echo '[]' ;;
  "pr view") printf '{"number":%s,"title":"PR %s","state":"OPEN","baseRefName":"main"}\n' "$3" "$3" ;;
  "repo view") echo '{"nameWithOwner":"acme/api","defaultBranchRef":{"name":"main"}}' ;;
  "auth status") echo 'Logged in to github.com' ;;
  "api "*) echo '[{"number":4,"title":"v1.0","state":"open","open_issues":3,"closed_issues":0}]' ;;
  *) echo "gh stub: unsupported: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$BIN/gh"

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
      (cd "$WORK" && PATH="$BIN:$PATH" claude -p "$prompt" --output-format stream-json --verbose \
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
