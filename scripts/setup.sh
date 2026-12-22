#!/usr/bin/env sh
# Local setup script for ai-setup.
# Installs skills and agents into ~/.agents (or --target <dir>), adapting
# pinned subagent model tiers for the selected model family (claude or gemini).
#
# Usage:
#   scripts/setup.sh [--family claude|gemini] [--target <dir>]
#                    [--agents-only | --skills-only] [--dry-run]
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TARGET="${HOME}/.agents"
FAMILY=""
INSTALL_SKILLS=1
INSTALL_AGENTS=1
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: scripts/setup.sh [options]

Install ai-setup skills and subagents into ~/.agents (or --target <dir>).
Pinned subagent model tiers are mapped to the chosen model family; agents
configured with `model: inherit` always stay on `inherit`. For gemini, the
Claude Code-only `effort:` field is removed.

Options:
  --family <claude|gemini>  Model family for pinned subagent tiers
                            (prompted interactively when omitted on a TTY)
  --target <dir>            Destination directory (default: ~/.agents)
  --agents-only             Install only agents (skip skills)
  --skills-only             Install only skills (skip agents)
  --dry-run                 Show planned actions without modifying files
  -h, --help                Show this help

Model tier mapping (Antigravity agent files accept only inherit, flash, pro):
  Fast / low-cost  haiku   -> flash
  Balanced         sonnet  -> pro
  Deep reasoning   opus    -> pro
  Frontier         fable   -> pro
  Match parent     inherit -> inherit

Antigravity reads global agents from ~/.gemini/config/agents, not
~/.agents/agents: pass --target ~/.gemini/config --agents-only for them.
EOF
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

normalize_family() {
  case "$1" in
    claude|Claude|CLAUDE) printf 'claude\n' ;;
    gemini|Gemini|GEMINI) printf 'gemini\n' ;;
    *) return 1 ;;
  esac
}

map_model() {
  # map_model <family> <canonical_model>
  case "$1:$2" in
    claude:*)       printf '%s\n' "$2" ;;
    gemini:haiku)   printf '%s\n' "flash" ;;
    gemini:sonnet)  printf '%s\n' "pro" ;;
    gemini:opus)    printf '%s\n' "pro" ;;
    gemini:fable)   printf '%s\n' "pro" ;;
    gemini:inherit) printf '%s\n' "inherit" ;;
    *)              printf '%s\n' "$2" ;;
  esac
}

extract_model() {
  awk '
    NR == 1 && $0 == "---" { in_fm = 1; next }
    in_fm && $0 == "---"   { exit }
    in_fm && /^model:[[:space:]]*/ {
      sub(/^model:[[:space:]]*/, "")
      sub(/[[:space:]]*$/, "")
      print
      exit
    }
  ' "$1"
}

has_effort() {
  awk '
    NR == 1 && $0 == "---" { in_fm = 1; next }
    in_fm && $0 == "---"   { exit }
    in_fm && /^effort:/    { found = 1; exit }
    END { exit !found }
  ' "$1"
}

render_agent() {
  # render_agent <src> <dest> <mapped_model>; also drops `effort:` (Claude only)
  awk -v new_model="$3" '
    NR == 1 && $0 == "---" { in_fm = 1; print; next }
    in_fm && $0 == "---"   { in_fm = 0; print; next }
    in_fm && /^model:[[:space:]]*/ { print "model: " new_model; next }
    in_fm && /^effort:/ { next }
    { print }
  ' "$1" > "$2"
}

prompt_family() {
  if [ ! -t 0 ]; then
    die "non-interactive shell: pass --family claude or --family gemini"
  fi
  printf 'Select model family for pinned subagent tiers:\n' >&2
  printf '  1) claude  (haiku / sonnet / opus / fable)\n' >&2
  printf '  2) gemini  (flash / pro / pro / pro)\n' >&2
  printf 'Choice [1/2]: ' >&2
  if ! IFS= read -r choice; then
    die "no model family selected"
  fi
  case "$choice" in
    1) FAMILY="claude" ;;
    2) FAMILY="gemini" ;;
    *) FAMILY=$(normalize_family "$choice") || die "invalid choice: $choice (expected claude or gemini)" ;;
  esac
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --family)
      [ "$#" -ge 2 ] || die "--family requires an argument (claude or gemini)"
      FAMILY=$(normalize_family "$2") || die "invalid --family value: $2 (expected claude or gemini)"
      shift 2
      ;;
    --family=*)
      val=${1#*=}
      FAMILY=$(normalize_family "$val") || die "invalid --family value: $val (expected claude or gemini)"
      shift
      ;;
    --target)
      [ "$#" -ge 2 ] || die "--target requires a directory path"
      TARGET="$2"
      shift 2
      ;;
    --target=*)
      TARGET=${1#*=}
      shift
      ;;
    --agents-only)
      INSTALL_SKILLS=0
      shift
      ;;
    --skills-only)
      INSTALL_AGENTS=0
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (see --help)"
      ;;
  esac
done

if [ "$INSTALL_SKILLS" -eq 0 ] && [ "$INSTALL_AGENTS" -eq 0 ]; then
  die "--agents-only and --skills-only cannot be used together"
fi

if [ "$INSTALL_AGENTS" -eq 1 ] && [ -z "$FAMILY" ]; then
  prompt_family
fi

if [ "$INSTALL_SKILLS" -eq 1 ]; then
  skills_dir="${TARGET}/skills"
  if [ "$DRY_RUN" -eq 0 ]; then
    mkdir -p "$skills_dir"
  fi
  for src in "$ROOT"/skills/*; do
    [ -d "$src" ] && [ -f "$src/SKILL.md" ] || continue
    name=$(basename "$src")
    dest="${skills_dir}/${name}"
    if [ -e "$dest" ] && [ ! -L "$dest" ]; then
      die "refusing to overwrite existing non-symlink at $dest; remove or move it first"
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
      printf '[dry-run] LINK: %s -> %s\n' "$dest" "$src"
    else
      rm -f "$dest"
      ln -s "$src" "$dest"
      printf 'LINK: %s -> %s\n' "$dest" "$src"
    fi
  done
fi

if [ "$INSTALL_AGENTS" -eq 1 ]; then
  agents_dir="${TARGET}/agents"
  if [ "$DRY_RUN" -eq 0 ]; then
    mkdir -p "$agents_dir"
  fi
  for src in "$ROOT"/agents/*.md; do
    [ -f "$src" ] || continue
    name=$(basename "$src")
    dest="${agents_dir}/${name}"
    if [ -d "$dest" ] && [ ! -L "$dest" ]; then
      die "refusing to overwrite directory at $dest"
    fi
    src_model=$(extract_model "$src")
    mapped=$(map_model "$FAMILY" "$src_model")
    render=0
    if [ "$mapped" != "$src_model" ]; then render=1; fi
    if [ "$FAMILY" = gemini ] && has_effort "$src"; then render=1; fi
    if [ "$render" -eq 0 ]; then
      if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] LINK: %s -> %s (model: %s)\n' "$dest" "$src" "${mapped:-unset}"
      else
        rm -f "$dest"
        ln -s "$src" "$dest"
        printf 'LINK: %s -> %s (model: %s)\n' "$dest" "$src" "${mapped:-unset}"
      fi
    else
      if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] WRITE: %s (model: %s -> %s)\n' "$dest" "$src_model" "$mapped"
      else
        # Remove any existing symlink first so redirection never modifies the source file.
        rm -f "$dest"
        render_agent "$src" "$dest" "$mapped"
        printf 'WRITE: %s (model: %s -> %s)\n' "$dest" "$src_model" "$mapped"
      fi
    fi
  done
fi
