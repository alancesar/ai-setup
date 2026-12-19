#!/usr/bin/env sh
# Repository check for ai-setup. Used locally, in CI, and by agents.
# Prints one "ERROR: <reason>" line per failure and a summary; exits 1 on any error.
# Usage: scripts/check.sh [--verbose]
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 1

VERBOSE=0
[ "${1:-}" = "--verbose" ] && VERBOSE=1

errors=0
checks=0
err() { printf 'ERROR: %s\n' "$*"; errors=$((errors + 1)); }
ok() { [ "$VERBOSE" -eq 1 ] && printf 'OK: %s\n' "$*"; return 0; }
step() { checks=$((checks + 1)); }

# Agents and SKILL.md must stay small enough to load without truncation.
SKILL_MAX_LINES=250

tracked() { git ls-files -- "$@"; }

# 1. Shell scripts pass shellcheck (required in CI, optional locally).
step
if command -v shellcheck >/dev/null 2>&1; then
  for f in $(tracked '*.sh'); do
    if out=$(shellcheck -S warning "$f" 2>&1); then ok "shellcheck $f"; else
      err "shellcheck failed for $f (run: shellcheck $f)"
      [ "$VERBOSE" -eq 1 ] && printf '%s\n' "$out"
    fi
  done
elif [ "${CI:-}" = "true" ]; then
  err "shellcheck is not installed in CI"
else
  printf 'WARN: shellcheck not installed; skipping (brew install shellcheck)\n'
fi

# 2. JSON files parse.
step
for f in $(tracked '*.json'); do
  if jq empty "$f" >/dev/null 2>&1; then ok "json $f"; else err "invalid JSON: $f (run: jq empty $f)"; fi
done

# 3. SKILL.md and agent files have frontmatter with name and description.
step
for f in $(tracked 'skills/*/SKILL.md' 'agents/*.md'); do
  fm=$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$f")
  if [ -z "$fm" ]; then err "missing frontmatter: $f"; continue; fi
  printf '%s\n' "$fm" | grep -q '^name: ' || err "frontmatter without 'name:' in $f"
  printf '%s\n' "$fm" | grep -q '^description: ' || err "frontmatter without 'description:' in $f"
done

# 4. SKILL.md stays under the line budget (move detail to references/).
step
for f in $(tracked 'skills/*/SKILL.md'); do
  n=$(wc -l < "$f" | tr -d ' ')
  if [ "$n" -gt "$SKILL_MAX_LINES" ]; then err "$f has $n lines (max $SKILL_MAX_LINES); move detail to references/"; else ok "$f $n lines"; fi
done

# 5. Each agent matches its ai-readiness template copy byte for byte.
step
for f in $(tracked 'agents/*.md'); do
  name=$(basename "$f" .md)
  tpl="skills/ai-readiness/resources/${name}-agent-template.md"
  if [ ! -f "$tpl" ]; then err "no template for $f (expected $tpl)"; continue; fi
  if cmp -s "$f" "$tpl"; then ok "$f == $tpl"; else err "$f and $tpl differ (copy the edited one over the other)"; fi
done

# 6. Relative Markdown links resolve (code fences and placeholders skipped).
step
for f in $(tracked '*.md'); do
  dir=$(dirname "$f")
  awk '/^[[:space:]]*```/{fence=!fence; next} !fence{print}' "$f" \
    | grep -oE '\]\([^)]+\)' | sed -E 's/^\]\(//; s/\)$//; s/[[:space:]].*$//' \
    | while IFS= read -r target; do
        case "$target" in
          http://*|https://*|mailto:*|\#*) continue ;;
        esac
        path=${target%%#*}
        # Placeholders such as (url) have neither a slash nor a dot.
        case "$path" in */*|*.*) ;; *) continue ;; esac
        [ -e "$dir/$path" ] || printf 'ERROR: broken link in %s: %s\n' "$f" "$target"
      done
done > "${TMPDIR:-/tmp}/ai-setup-links.$$"
link_errors=$(grep -c '^ERROR' "${TMPDIR:-/tmp}/ai-setup-links.$$" || true)
cat "${TMPDIR:-/tmp}/ai-setup-links.$$"
rm -f "${TMPDIR:-/tmp}/ai-setup-links.$$"
errors=$((errors + link_errors))

if [ "$errors" -gt 0 ]; then
  printf 'FAIL: %s error(s) across %s check groups\n' "$errors" "$checks"
  exit 1
fi
printf 'PASS: %s check groups\n' "$checks"
