#!/bin/sh
# Read-only AI Readiness repository scanner.
# Inspects Harness (root map, layout, walls, memory, skills), Loop (check
# command, hooks, CI) and Graph (CODEOWNERS, REVIEW.md, branch protection)
# without modifying files. It never opens secret files and reads settings
# by key and count only.
#
# Usage: audit.sh [repo_root] [--json] [--gh]
#   --json  print findings as a JSON array (needs jq) instead of text
#   --gh    also read branch protection with `gh api` (read-only, needs gh auth)
#
# Output: one finding per line, prefixed OK: / WARN: / ERROR: / INFO:,
# then a SUMMARY line. Exit 0 after a completed scan, 1 on usage errors.
set -eu

REPO="."
JSON=0
GH=0
for arg in "$@"; do
  case "$arg" in
    --json) JSON=1 ;;
    --gh) GH=1 ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    -*) echo "ERROR: unknown option: $arg (see --help)" >&2; exit 1 ;;
    *) REPO="$arg" ;;
  esac
done

if [ ! -d "$REPO" ]; then
  echo "ERROR: directory not found: $REPO" >&2
  exit 1
fi
if [ "$JSON" -eq 1 ] && ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: --json needs jq (install jq or drop --json)" >&2
  exit 1
fi

cd "$REPO"
ROOT=$(pwd)
FINDINGS=$(mktemp "${TMPDIR:-/tmp}/ai-readiness-audit.XXXXXX")
trap 'rm -f "$FINDINGS"' EXIT
SECTION=""
HAS_JQ=0
command -v jq >/dev/null 2>&1 && HAS_JQ=1

section() {
  SECTION="$1"
  [ "$JSON" -eq 0 ] && printf '\n[%s]\n' "$1"
  return 0
}

# emit LEVEL MESSAGE
emit() {
  printf '%s\t%s\t%s\n' "$1" "$SECTION" "$2" >> "$FINDINGS"
  [ "$JSON" -eq 0 ] && printf '%s: %s\n' "$1" "$2"
  return 0
}

[ "$JSON" -eq 0 ] && printf '=== AI Readiness Audit: %s ===\n' "$ROOT"

# ---------------------------------------------------------------------------
section "root-map"
found_root=0
for f in AGENTS.md CLAUDE.md GEMINI.md; do
  [ -f "$f" ] || continue
  found_root=1
  lines=$(wc -l < "$f" | tr -d ' ')
  bytes=$(wc -c < "$f" | tr -d ' ')
  if [ "$lines" -gt 150 ] || [ "$bytes" -gt 10240 ]; then
    emit ERROR "$f is $lines lines / $bytes bytes (target <= 120 / 8 KB); split detail into linked docs"
  elif [ "$lines" -gt 120 ] || [ "$bytes" -gt 8192 ]; then
    emit WARN "$f is $lines lines / $bytes bytes (target <= 120 / 8 KB)"
  else
    emit OK "$f is $lines lines / $bytes bytes"
  fi
done
if [ "$found_root" -eq 0 ]; then
  emit ERROR "no AGENTS.md, CLAUDE.md, or GEMINI.md"
elif [ -f CLAUDE.md ] && [ -f AGENTS.md ]; then
  if grep -q "@AGENTS.md" CLAUDE.md; then
    emit OK "CLAUDE.md delegates to @AGENTS.md"
  else
    emit WARN "CLAUDE.md and AGENTS.md both exist but CLAUDE.md does not import @AGENTS.md (risk of divergent copies)"
  fi
fi
for f in AGENTS.md CLAUDE.md; do
  [ -f "$f" ] || continue
  caps=$(grep -cE '\b(NEVER|ALWAYS|MUST|IMPORTANT|CRITICAL)\b' "$f" || true)
  [ "$caps" -gt 0 ] && emit WARN "$f has $caps line(s) with all-caps emphasis; state the reason in plain words instead"
done

# ---------------------------------------------------------------------------
section "hard-rules"
rule_files=""
for f in AGENTS.md CLAUDE.md; do [ -f "$f" ] && rule_files="$rule_files $f"; done
if [ -n "$rule_files" ]; then
  # shellcheck disable=SC2086
  rules=$(grep -niE "\b(never|always|must|do not|don't)\b" $rule_files 2>/dev/null || true)
  count=$(printf '%s' "$rules" | grep -c . || true)
  emit INFO "$count hard-rule line(s) to classify as deny rule / hook / CI check / judgment"
  printf '%s\n' "$rules" | head -n 30 | while IFS= read -r line; do
    [ -n "$line" ] && emit INFO "rule: $(printf '%s' "$line" | cut -c1-160)"
  done
  [ "$count" -gt 30 ] && emit INFO "(first 30 of $count shown)"
fi

# ---------------------------------------------------------------------------
section "layout"
for sub in skills agents hooks; do
  a_cnt=0; c_cnt=0; c_nonsym=0
  [ -d ".agents/$sub" ] && a_cnt=$(find ".agents/$sub" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')
  if [ -d ".claude/$sub" ]; then
    c_cnt=$(find ".claude/$sub" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')
    c_nonsym=$(find ".claude/$sub" -mindepth 1 -maxdepth 1 ! -type l | wc -l | tr -d ' ')
  fi
  if [ "$c_nonsym" -gt 0 ] && [ "$a_cnt" -gt 0 ]; then
    emit WARN "$sub: $c_nonsym non-symlink entr(ies) in .claude/$sub while .agents/$sub exists (possible divergent copies)"
  else
    emit OK "$sub: .agents=$a_cnt .claude=$c_cnt (non-symlink in .claude: $c_nonsym)"
  fi
done
broken=""
[ -d .claude ] && broken=$(find .claude -type l ! -exec test -e {} \; -print 2>/dev/null || true)
if [ -n "$broken" ]; then
  printf '%s\n' "$broken" | while IFS= read -r l; do emit ERROR "broken symlink: $l"; done
else
  emit OK "no broken symlinks in .claude/"
fi

# ---------------------------------------------------------------------------
section "permissions"
SETTINGS=".claude/settings.json"
if [ ! -f "$SETTINGS" ]; then
  emit ERROR "no $SETTINGS (no project deny/ask rules)"
elif [ "$HAS_JQ" -eq 0 ]; then
  emit WARN "$SETTINGS present; install jq for rule counts and checks"
elif ! jq empty "$SETTINGS" 2>/dev/null; then
  emit ERROR "$SETTINGS is invalid JSON"
else
  deny_cnt=$(jq '(.permissions.deny // []) | length' "$SETTINGS")
  ask_cnt=$(jq '(.permissions.ask // []) | length' "$SETTINGS")
  allow_cnt=$(jq '(.permissions.allow // []) | length' "$SETTINGS")
  emit INFO "deny: $deny_cnt | ask: $ask_cnt | allow: $allow_cnt | top-level keys: $(jq -r 'keys | join(",")' "$SETTINGS")"
  deny_all=$(jq -r '(.permissions.deny // [])[]' "$SETTINGS")
  check_deny() { # check_deny <grep -E pattern> <label>
    if printf '%s\n' "$deny_all" | grep -qE "$1"; then
      emit OK "deny covers $2"
    else
      emit WARN "no deny rule for $2"
    fi
  }
  check_deny 'Read\([^)]*\.env' "reading .env files"
  check_deny 'rm -rf' "rm -rf"
  check_deny 'push (--force|-f)' "force-push"
  check_deny '(reset --hard|\* --hard)' "git reset --hard"
  check_deny '(git clean|checkout --|git restore|stash drop)' "discarding uncommitted work (clean / checkout -- / restore / stash drop)"
  check_deny 'gh pr merge|merge\*' "merging PRs"
  check_deny 'Edit\([^)]*(\.claude|check)' "edits to .claude/ or the check script"
  broad=$(jq -r '(.permissions.allow // [])[]' "$SETTINGS" \
    | grep -E '^Bash(\(\*\)|\((sh|bash|zsh|python3?|node|npx|npm run|pnpm|yarn|uv run|go run|git push|git|gh|curl|docker) ?\*?\))?$' || true)
  if [ -n "$broad" ]; then
    printf '%s\n' "$broad" | while IFS= read -r r; do
      emit WARN "broad allow rule '$r' skips the auto-mode classifier; remove it or narrow it"
    done
  else
    emit OK "no broad allow rules"
  fi
fi

# ---------------------------------------------------------------------------
section "hooks"
if [ -f "$SETTINGS" ] && [ "$HAS_JQ" -eq 1 ] && jq empty "$SETTINGS" 2>/dev/null; then
  events=$(jq -r '(.hooks // {}) | keys | join(",")' "$SETTINGS")
  emit INFO "hook events: ${events:-none}"
  if jq -e '.hooks.Stop' "$SETTINGS" >/dev/null 2>&1; then
    emit OK "Stop hook configured"
  else
    emit WARN "no Stop hook (agents can stop with failing checks); see resources/stop-hook-template.md"
  fi
  jq -r '[.hooks // {} | to_entries[] | .key as $e | .value[]?.hooks[]? | "\($e): \(.command // .type)"] | .[]' "$SETTINGS" 2>/dev/null \
    | while IFS= read -r h; do emit INFO "repo hook runs: $(printf '%s' "$h" | cut -c1-160)"; done
fi
if [ -f .mcp.json ]; then
  if [ "$HAS_JQ" -eq 1 ] && jq empty .mcp.json 2>/dev/null; then
    emit WARN "repo defines MCP servers in .mcp.json: $(jq -r '(.mcpServers // {}) | keys | join(", ")' .mcp.json); review before trusting this folder"
  else
    emit WARN "repo has .mcp.json; review before trusting this folder"
  fi
fi
[ -f .claude/settings.local.json ] && emit INFO ".claude/settings.local.json present (personal; should be gitignored)"

# ---------------------------------------------------------------------------
section "memory"
adr_found=$(find . -maxdepth 3 \( -iname "decisions.md" -o -iname "*adr*" \) -not -path "*/.git/*" -not -path "*/node_modules/*" 2>/dev/null | head -n 5 | tr '\n' ' ')
if [ -n "$adr_found" ]; then emit OK "ADR / decisions docs: $adr_found"; else emit WARN "no decisions.md / ADR log"; fi
harness_found=$(find . -maxdepth 3 -iname "*agent-harness*.md" -not -path "*/.git/*" -not -path "*/node_modules/*" 2>/dev/null | head -n 3 | tr '\n' ' ')
if [ -n "$harness_found" ]; then emit OK "harness registry: $harness_found"; else emit WARN "no agent-harness.md registry"; fi
if git check-ignore -q PROGRESS.md 2>/dev/null; then emit OK "PROGRESS.md is gitignored"; else emit WARN "PROGRESS.md is not gitignored"; fi

# ---------------------------------------------------------------------------
section "checks-and-ci"
stacks=""
for m in go.mod backend/go.mod package.json frontend/package.json pyproject.toml Cargo.toml; do
  [ -f "$m" ] && stacks="$stacks $m"
done
emit INFO "manifests:${stacks:- none detected}"

check_cmd=""
if [ -x scripts/check.sh ] || [ -f scripts/check.sh ]; then check_cmd="scripts/check.sh"
elif [ -f Makefile ] && grep -qE '^check:' Makefile; then check_cmd="make check"
elif [ -f package.json ] && grep -q '"check"' package.json; then check_cmd="npm run check"
elif [ -f justfile ] && grep -qE '^check:' justfile; then check_cmd="just check"
fi
if [ -n "$check_cmd" ]; then emit OK "unified check command: $check_cmd"; else emit ERROR "no unified check command (scripts/check.sh, make check, npm run check, just check)"; fi

for gcfg in .golangci.yml backend/.golangci.yml; do
  [ -f "$gcfg" ] || continue
  if grep -q "depguard" "$gcfg"; then emit OK "$gcfg enables depguard"; else emit WARN "$gcfg does not enable depguard (no boundary check)"; fi
done

if [ -d .github/workflows ]; then
  wf_cnt=$(find .github/workflows -maxdepth 1 \( -name "*.yml" -o -name "*.yaml" \) | wc -l | tr -d ' ')
  emit OK "$wf_cnt GitHub Actions workflow(s)"
  if [ -n "$check_cmd" ]; then
    if grep -rqF "$check_cmd" .github/workflows; then
      emit OK "CI runs $check_cmd"
    else
      emit WARN "CI does not appear to run $check_cmd (hook, agents and CI may disagree)"
    fi
  fi
  if [ -f go.mod ] || [ -f backend/go.mod ]; then
    if grep -rq -- "-race" .github/workflows; then emit OK "Go -race in CI"; else emit WARN "Go tests in CI lack -race"; fi
  fi
else
  emit ERROR "no .github/workflows/ (no CI gate on PRs)"
fi

owners=""
for f in .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS; do [ -f "$f" ] && owners="$f" && break; done
if [ -n "$owners" ]; then
  emit OK "CODEOWNERS: $owners"
  for p in .github .claude; do
    grep -q "$p" "$owners" || emit WARN "CODEOWNERS does not cover $p/"
  done
else
  emit WARN "no CODEOWNERS (changes to checks and harness files need no owner approval)"
fi
if [ -f REVIEW.md ]; then emit OK "REVIEW.md present"; else emit INFO "no REVIEW.md (optional reviewer guidance)"; fi

# ---------------------------------------------------------------------------
section "skills"
if [ -d .agents/skills ]; then
  s_list=$(find .agents/skills -mindepth 1 -maxdepth 1 -exec basename {} \; | sort | tr '\n' ' ')
  s_cnt=$(printf '%s' "$s_list" | wc -w | tr -d ' ')
  emit INFO "$s_cnt repo skill(s): $s_list(cross-check against the manifests)"
else
  emit INFO "no repo skills in .agents/skills/"
fi

# ---------------------------------------------------------------------------
if [ "$GH" -eq 1 ]; then
  section "branch-protection"
  if ! command -v gh >/dev/null 2>&1; then
    emit WARN "--gh given but gh is not installed"
  elif ! repo_slug=$(gh repo view --json nameWithOwner,defaultBranchRef -q '.nameWithOwner + " " + .defaultBranchRef.name' 2>/dev/null); then
    emit WARN "gh could not read this repository (not on GitHub, or gh not authenticated)"
  else
    slug=${repo_slug% *}; branch=${repo_slug#* }
    if prot=$(gh api "repos/$slug/branches/$branch/protection" 2>/dev/null); then
      emit OK "branch protection on $branch"
      printf '%s' "$prot" | jq -e '.required_status_checks.contexts | length > 0' >/dev/null 2>&1 \
        && emit OK "required status checks: $(printf '%s' "$prot" | jq -r '.required_status_checks.contexts | join(", ")')" \
        || emit WARN "no required status checks on $branch"
      printf '%s' "$prot" | jq -e '.enforce_admins.enabled == true' >/dev/null 2>&1 \
        && emit OK "rules apply to admins" \
        || emit WARN "branch rules do not apply to admins (agents push as you)"
      printf '%s' "$prot" | jq -e '.required_pull_request_reviews.require_code_owner_reviews == true' >/dev/null 2>&1 \
        && emit OK "code-owner review required" \
        || emit INFO "code-owner review not required (fine for solo repos if merging does not deploy)"
    else
      emit WARN "no branch protection on $branch (or no permission to read it)"
    fi
  fi
fi

# ---------------------------------------------------------------------------
n_err=$(grep -c '^ERROR' "$FINDINGS" || true)
n_warn=$(grep -c '^WARN' "$FINDINGS" || true)
n_ok=$(grep -c '^OK' "$FINDINGS" || true)
if [ "$JSON" -eq 1 ]; then
  jq -R -s --arg root "$ROOT" '
    split("\n") | map(select(length > 0) | split("\t") | {level: .[0], section: .[1], message: .[2]})
    | {root: $root,
       summary: {errors: (map(select(.level == "ERROR")) | length),
                 warnings: (map(select(.level == "WARN")) | length),
                 ok: (map(select(.level == "OK")) | length)},
       findings: .}' "$FINDINGS"
else
  printf '\nSUMMARY: %s error(s), %s warning(s), %s ok\n' "$n_err" "$n_warn" "$n_ok"
fi
