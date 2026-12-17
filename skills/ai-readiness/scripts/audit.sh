#!/bin/sh
# Read-only AI Readiness repository scanner.
# Inspects Harness (root map, .agents/.claude layout, walls, memory, skills)
# and Loop (stack sensors, unified check, CI) without modifying any files.
set -eu

REPO="${1:-.}"
if [ ! -d "$REPO" ]; then
  echo "error: directory not found: $REPO" >&2
  exit 1
fi

cd "$REPO"
ROOT=$(pwd)

printf "=== AI Readiness Audit: %s ===\n\n" "$ROOT"

# 1. Root context files (Map vs Manual)
printf "[1] Root Context Files (target: AGENTS.md <= 120 lines / 8 KB)\n"
found_root=0
for f in AGENTS.md CLAUDE.md GEMINI.md; do
  if [ -f "$f" ]; then
    found_root=1
    lines=$(wc -l < "$f" | tr -d ' ')
    bytes=$(wc -c < "$f" | tr -d ' ')
    status="OK"
    if [ "$lines" -gt 150 ] || [ "$bytes" -gt 10240 ]; then
      status="WARN: truncation/bloat risk"
    elif [ "$lines" -gt 120 ] || [ "$bytes" -gt 8192 ]; then
      status="NOTE: slightly large"
    fi
    extra=""
    if [ "$f" = "CLAUDE.md" ] && grep -q "@AGENTS.md" "$f" 2>/dev/null; then
      extra=" (delegates to @AGENTS.md)"
    fi
    printf "  - %-10s %4s lines | %6s bytes | %s%s\n" "$f" "$lines" "$bytes" "$status" "$extra"
  fi
done
if [ "$found_root" -eq 0 ]; then
  printf "  - MISSING: no AGENTS.md, CLAUDE.md, or GEMINI.md found\n"
fi
printf "\n"

# 2. Canonical .agents/ and .claude/ hygiene
printf "[2] Customization Layout (.agents/ canonical -> .claude/ symlinks)\n"
for sub in skills agents hooks; do
  a_cnt=0
  c_cnt=0
  c_nonsym=0
  names=""
  if [ -d ".agents/$sub" ]; then
    a_cnt=$(find ".agents/$sub" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')
    if [ "$sub" != "skills" ] && [ "$a_cnt" -gt 0 ]; then
      names=$(find ".agents/$sub" -mindepth 1 -maxdepth 1 -exec basename {} \; | sort | tr '\n' ',' | sed 's/,$//; s/,/, /g')
    fi
  fi
  if [ -d ".claude/$sub" ]; then
    c_cnt=$(find ".claude/$sub" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')
    c_nonsym=$(find ".claude/$sub" -mindepth 1 -maxdepth 1 ! -type l | wc -l | tr -d ' ')
  fi
  if [ -n "$names" ]; then
    printf "  - %-7s .agents: %2s | .claude: %2s (non-symlink in .claude: %s) [%s]\n" "$sub" "$a_cnt" "$c_cnt" "$c_nonsym" "$names"
  else
    printf "  - %-7s .agents: %2s | .claude: %2s (non-symlink in .claude: %s)\n" "$sub" "$a_cnt" "$c_cnt" "$c_nonsym"
  fi
done
broken=""
if [ -d ".claude" ]; then
  broken=$(find .claude -type l ! -exec test -e {} \; -print 2>/dev/null || true)
fi
if [ -n "$broken" ]; then
  printf "  - BROKEN SYMLINKS in .claude/:\n%s\n" "$broken"
else
  printf "  - Broken symlinks in .claude/: none\n"
fi
printf "\n"

# 3. Permission walls & hooks (.claude/settings.json)
printf "[3] Permission Walls & Hooks (.claude/settings.json)\n"
if [ -f ".claude/settings.json" ]; then
  if command -v jq >/dev/null 2>&1; then
    if jq empty .claude/settings.json 2>/dev/null; then
      deny_cnt=$(jq '(.permissions.deny // []) | length' .claude/settings.json)
      ask_cnt=$(jq '(.permissions.ask // []) | length' .claude/settings.json)
      hooks_cnt=$(jq '(.hooks // {}) | keys | length' .claude/settings.json)
      printf "  - JSON valid | deny rules: %s | ask rules: %s | hook events: %s\n" "$deny_cnt" "$ask_cnt" "$hooks_cnt"
      for pat in ".env" "rm -rf" "push --force"; do
        if grep -q "$pat" .claude/settings.json 2>/dev/null; then
          printf "    [OK]      deny/guard mentions '%s'\n" "$pat"
        else
          printf "    [MISSING] no rule mentioning '%s'\n" "$pat"
        fi
      done
    else
      printf "  - ERROR: .claude/settings.json is invalid JSON\n"
    fi
  else
    printf "  - Present (install jq for detailed rule counts)\n"
  fi
else
  printf "  - MISSING: no .claude/settings.json\n"
fi
printf "\n"

# 4. Durable & scratch memory
printf "[4] Memory (ADRs, Harness Registry, PROGRESS.md)\n"
adr_found=$(find . -maxdepth 3 \( -iname "decisions.md" -o -iname "*adr*" \) -not -path "*/.git/*" -not -path "*/node_modules/*" 2>/dev/null | head -n 5 || true)
if [ -n "$adr_found" ]; then
  printf "  - ADR / decisions docs: %s\n" "$(echo "$adr_found" | tr '\n' ' ')"
else
  printf "  - MISSING: no decisions.md / ADR log found\n"
fi
harness_found=$(find . -maxdepth 3 -iname "*harness*.md" -not -path "*/.git/*" -not -path "*/node_modules/*" 2>/dev/null | head -n 3 || true)
if [ -n "$harness_found" ]; then
  printf "  - Harness registry: %s\n" "$(echo "$harness_found" | tr '\n' ' ')"
else
  printf "  - MISSING: no agent-harness.md registry found\n"
fi
if [ -f ".gitignore" ] && grep -qx "PROGRESS.md" .gitignore 2>/dev/null; then
  printf "  - PROGRESS.md in .gitignore: OK\n"
else
  printf "  - MISSING: PROGRESS.md not listed in .gitignore\n"
fi
printf "\n"

# 5. Stack, Sensors & CI
printf "[5] Stack, Mechanical Sensors & CI\n"
stacks=""
for m in go.mod backend/go.mod package.json frontend/package.json pyproject.toml Cargo.toml; do
  if [ -f "$m" ]; then
    stacks="$stacks $m"
  fi
done
printf "  - Manifests:%s\n" "${stacks:- none detected}"

if [ -f "Makefile" ]; then
  if grep -qE '^check:' Makefile; then
    printf "  - Unified check target in Makefile: OK (make check)\n"
  else
    printf "  - MISSING: no unified 'check:' target in Makefile\n"
  fi
elif [ -f "package.json" ] && grep -q '"check"' package.json 2>/dev/null; then
  printf "  - Unified check script in package.json: OK\n"
elif [ -f "justfile" ] && grep -qE '^check:' justfile 2>/dev/null; then
  printf "  - Unified check target in justfile: OK\n"
else
  printf "  - NOTE: no unified 'check' command detected\n"
fi

for gcfg in .golangci.yml backend/.golangci.yml; do
  if [ -f "$gcfg" ]; then
    if grep -q "depguard" "$gcfg"; then
      printf "  - Go boundary linter (%s): depguard enabled\n" "$gcfg"
    else
      printf "  - Go linter (%s): depguard NOT enabled\n" "$gcfg"
    fi
  fi
done

if [ -d ".github/workflows" ]; then
  wf_cnt=$(find .github/workflows -maxdepth 1 \( -name "*.yml" -o -name "*.yaml" \) | wc -l | tr -d ' ')
  race_flag="no"
  if grep -rq -- "-race" .github/workflows 2>/dev/null; then
    race_flag="yes"
  fi
  printf "  - GitHub Actions workflows: %s (Go -race in CI: %s)\n" "$wf_cnt" "$race_flag"
else
  printf "  - NOTE: no .github/workflows/ detected\n"
fi
printf "\n"

# 6. Installed repo skills (check against manifests for junk-drawer bloat)
printf "[6] Installed Repo Skills (.agents/skills/)\n"
if [ -d ".agents/skills" ]; then
  s_list=$(find .agents/skills -mindepth 1 -maxdepth 1 -exec basename {} \; | sort)
  s_cnt=$(printf "%s\n" "$s_list" | grep -c . || true)
  printf "  - Count: %s\n" "$s_cnt"
  if [ "$s_cnt" -gt 0 ]; then
    printf "  - Names: %s\n" "$(printf "%s" "$s_list" | tr '\n' ', ' | sed 's/, $//')"
  fi
else
  printf "  - None\n"
fi
