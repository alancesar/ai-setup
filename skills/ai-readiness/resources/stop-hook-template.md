# Stop Hook Template (`on-stop.sh`)

Read when agents end sessions with failing checks, or before running long or unattended (cloud) sessions.

Asking an agent to run checks before it stops is an instruction, and instructions get skipped or lost after compaction. A `Stop` hook runs every time the agent tries to finish: if `scripts/check.sh` fails, the agent cannot stop, sees why, and goes back to fix it.

## Exit codes

| Exit | Effect |
|---|---|
| `0` | Checks passed; the agent may stop |
| `2` | Checks failed; the agent cannot stop and reads **stderr** |
| `1` / other | Treated as a broken hook: an error notice, and the agent stops anyway |

Test runners exit `1` on failure, so the script must convert failures to `exit 2` and write the output to stderr.

## Design rules

- **Cloud sessions only by default.** Hooks run outside the sandbox, so locally your test suite could reach everything on your machine. The template runs when `CLAUDE_CODE_REMOTE=true` or `CLAUDE_CODE_REMOTE_SESSION_ID` is set. Confirm which variable your Claude Code version sets in cloud sessions (`env | grep CLAUDE_CODE` inside one) and keep only that check. `STOP_HOOK_LOCAL=1` opts in locally.
- **Retry cap of 3.** An impossible check would otherwise keep a session busy (Claude Code's own cap on consecutive stop blocks is higher). After the cap the hook lets the agent stop with a warning, so failing code can still slip through: CI re-runs the checks before merge.
- **Bounded feedback.** Send the tail of the log (about 80 lines), not the whole thing.
- **Tell the agent not to work around the check.** If it believes the check is wrong, it should say what is blocking.
- **Keep a final line on stdout.** If stdout is empty and stderr mentions "no such file" (tests can print that), Claude Code may decide the script itself is missing.
- **Under 10 minutes.** Hooks are cancelled after that. Add a `timeout` or move slow checks to CI.
- **Protect it:** `Edit(/.claude/**)` and `Edit(/scripts/check.sh)` in `permissions.deny`, plus CODEOWNERS.

## Script (`.claude/hooks/on-stop.sh`, canonical in `.agents/hooks/`)

```sh
#!/usr/bin/env sh
# Stop hook: block the agent from finishing while scripts/check.sh fails.
# exit 0 = may stop; exit 2 = blocked, stderr goes back to the agent.
set -u

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ] && [ -z "${CLAUDE_CODE_REMOTE_SESSION_ID:-}" ] && [ "${STOP_HOOK_LOCAL:-}" != "1" ]; then
  echo "on-stop: local session, skipped"
  exit 0
fi

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 2

MAX_TRIES=3
STATE_DIR="${TMPDIR:-/tmp}/claude-stop-hook"
mkdir -p "$STATE_DIR"
COUNTER="$STATE_DIR/$(printf '%s' "$PWD" | cksum | cut -d' ' -f1).tries"
LOG="$STATE_DIR/check.log"

cat >/dev/null  # discard the hook's JSON input on stdin

if scripts/check.sh </dev/null >"$LOG" 2>&1; then
  rm -f "$COUNTER"
  echo "on-stop: checks passed"
  exit 0
fi

tries=$(( $(cat "$COUNTER" 2>/dev/null || echo 0) + 1 ))
if [ "$tries" -ge "$MAX_TRIES" ]; then
  rm -f "$COUNTER"
  printf '{"systemMessage":"scripts/check.sh still fails after %s attempts; stopping anyway. Re-run checks before merging."}\n' "$MAX_TRIES"
  exit 0
fi
echo "$tries" > "$COUNTER"

{
  printf 'scripts/check.sh failed (attempt %s of %s). Last lines:\n\n' "$tries" "$MAX_TRIES"
  tail -n 80 "$LOG" | cut -c1-300
  printf '\nFix the cause and run scripts/check.sh again. If you believe the check itself is wrong, do not change or work around it: say what is blocking and stop.\n'
} >&2
echo "on-stop: checks failed, sent back to the agent"
exit 2
```

## Wiring (`.claude/settings.json`)

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "sh \"$CLAUDE_PROJECT_DIR/.claude/hooks/on-stop.sh\"",
            "timeout": 600
          }
        ]
      }
    ]
  }
}
```

## Prove it

In a fresh clone in a temporary folder, with fake secrets only:

```sh
echo '{}' | CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$PWD" sh .claude/hooks/on-stop.sh; echo "exit=$?"   # expect exit=0
# break one test on purpose, then:
echo '{}' | CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$PWD" sh .claude/hooks/on-stop.sh; echo "exit=$?"   # expect exit=2 and the failure on stderr
```

Then confirm the hook is picked up with `/hooks`, and debug with `claude --debug` if it is not.
