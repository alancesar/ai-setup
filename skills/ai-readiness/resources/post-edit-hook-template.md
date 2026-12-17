# Fast Scoped `PostToolUse` Hook Template (Opt-In)

Use a `PostToolUse` hook **only** when a repository has fast, deterministic,
file- or package-scoped feedback (`< 3s`). Never run a slow full test suite on
every `Edit`/`Write` — intermediate edits during a multi-file refactor will not
compile yet, wasting latency and flooding the agent context with noise.

A `PostToolUse` hook is an **early local sensor**, never a replacement for the
unified end-of-task check (`make check` / `npm run check`).

---

## 1. Canonical Hook Script (`.agents/hooks/post-edit-check.sh`)

Store the script canonically in `.agents/hooks/post-edit-check.sh` (`chmod +x`)
and symlink it into `.claude/hooks/post-edit-check.sh`
(`ln -s ../../.agents/hooks/post-edit-check.sh .claude/hooks/post-edit-check.sh`).

Design rules:
- Read `tool_input.file_path` from JSON on `stdin` (exit `0` immediately if empty
  or outside source directories).
- Run **only** fast, scoped checks for that file or package (`< 3s` budget).
- Stay **silent on success** (no noise in the tool trace).
- On failure, emit only a concise tail (e.g., last 30 lines) so the agent sees
  the error without blowing up context.

```sh
#!/usr/bin/env sh
# Fast, file/package-scoped PostToolUse check (< 3s).
# Silent on pass; concise failure tail on error. Never runs full-repo suites.
set -eu

# Extract edited file path from Claude Code PostToolUse JSON payload on stdin.
FILE_PATH="$(python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
    ti = data.get("tool_input") or {}
    print(ti.get("file_path") or ti.get("path") or "")
except Exception:
    print("")
' 2>/dev/null || true)"

[ -z "$FILE_PATH" ] && exit 0
[ ! -f "$FILE_PATH" ] && exit 0

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
REL_PATH="${FILE_PATH#"$REPO_ROOT"/}"

run_scoped() {
  out="$("$@" 2>&1)" || {
    printf "%s\n" "$out" | tail -n 30 >&2
    exit 2
  }
}

case "$REL_PATH" in
  # Go: run fast unit tests for the edited package only (skip -race here; make check runs -race)
  *.go)
    PKG_DIR="$(dirname "$FILE_PATH")"
    run_scoped go test -short -count=1 "$PKG_DIR"
    ;;
  # TypeScript / JS: lint only the edited file (swap for `vitest related --run` if < 2s)
  *.ts|*.tsx|*.js|*.jsx)
    run_scoped npx --no-install oxlint "$FILE_PATH"
    ;;
  # Python: fast ruff check on the edited file
  *.py)
    run_scoped ruff check "$FILE_PATH"
    ;;
  # Rust: fast syntax/borrow check (adjust for workspace crate if large)
  *.rs)
    run_scoped cargo check --quiet
    ;;
esac

exit 0
```

> **Note on exit codes in Claude Code hooks:** `exit 2` surfaces `stderr` back
> to the model as actionable feedback after the edit; `exit 0` stays silent.
> During multi-file refactors where intermediate edits intentionally break
> compilation, keep the hook to formatting/linting or downgrade to exit `0` with
> a brief warning if it causes thrashing.

---

## 2. Wiring in `.claude/settings.json`

Merge the `hooks` block alongside your existing `permissions` block in
`.claude/settings.json`:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/post-edit-check.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```
