# `scripts/check.sh` Template

Read when a repository has no single command that decides whether a change passes, or when the Stop hook, CI, and cloud sessions each run different checks.

One script, used by everything: the developer, the agent, the Stop hook, and CI. If the hook and CI run different commands, a change can pass one and fail the other, and the agent learns to satisfy the wrong one.

## Requirements

- **Runs from a fresh clone on Ubuntu** (cloud sessions and CI start there). Installs dependencies and starts its own services (database, queues) only when they are missing.
- **Runs every check** and keeps going after a failure, so one run reports everything. It ends with a short list of what failed and exits non-zero if anything did.
- **Output is built for an agent:** silent or one line per passing check, `ERROR: <check>: <reason>` per failure, a final `PASS`/`FAIL` line, full logs written to a file whose path is printed. An agent greps `^ERROR` instead of reading 2,000 lines.
- **Fast:** aim for under 2 minutes. Anything slower moves to CI, and the script prints what it left out.
- **`--fast`** runs a deterministic subset (lint + typecheck + unit tests for changed packages) for the inner loop.
- **Fails loudly** when a tool is missing (`ERROR: golangci-lint not installed`) rather than skipping in silence. A skipped check that reports success is worse than no check.
- **Includes the acceptance tests** for the current task (see `verify-skill-template.md`).
- **Is protected:** `Edit(./scripts/check.sh)` in `permissions.deny` and a CODEOWNERS entry, because an agent that can edit the check can make anything pass.

## Skeleton

```sh
#!/usr/bin/env sh
# Unified repository check. Used by developers, agents, the Stop hook, and CI.
# Usage: scripts/check.sh [--fast]
set -u
cd "$(dirname "$0")/.." || exit 1

FAST=0; [ "${1:-}" = "--fast" ] && FAST=1
LOG_DIR="${TMPDIR:-/tmp}/check-logs"; mkdir -p "$LOG_DIR"
failed=""

run() { # run <name> <command...>
  name=$1; shift
  if "$@" >"$LOG_DIR/$name.log" 2>&1; then
    printf 'OK: %s\n' "$name"
  else
    printf 'ERROR: %s failed (log: %s)\n' "$name" "$LOG_DIR/$name.log"
    tail -n 20 "$LOG_DIR/$name.log" | sed 's/^/  /'
    failed="$failed $name"
  fi
}

need() { command -v "$1" >/dev/null 2>&1 || { printf 'ERROR: %s not installed\n' "$1"; failed="$failed missing:$1"; }; }

# --- Services (start only if needed) ---
# docker compose up -d --wait db

# --- Checks (replace with this repo's commands) ---
need <linter>
run lint       <lint command>
run typecheck  <typecheck command>
run unit       <unit test command>
if [ "$FAST" -eq 0 ]; then
  run acceptance <acceptance test command>
  run build      <build command>
fi

if [ -n "$failed" ]; then
  printf 'FAIL:%s\n' "$failed"
  exit 1
fi
[ "$FAST" -eq 1 ] && printf 'NOTE: --fast skipped acceptance and build\n'
printf 'PASS\n'
```

## Prove it

Break one thing per check (a lint error, a failing test, a type error), run the script, and confirm each produces one `ERROR` line and a non-zero exit. Revert and confirm `PASS`.
