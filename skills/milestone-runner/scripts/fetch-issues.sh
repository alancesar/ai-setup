#!/usr/bin/env bash
# Read-only helper for the milestone-runner skill.
# Fetches GitHub issues by milestone (URL/number/title), label(s), explicit
# issue numbers, or inclusive issue ranges, alongside open PRs and parsed
# Blocked-by / Blocks dependency links.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  fetch-issues.sh <github-milestone-url> [--state open|closed|all] [--brief]
  fetch-issues.sh [--repo owner/repo] --milestone <number|title> [--state open|closed|all] [--brief]
  fetch-issues.sh [--repo owner/repo] --label <name> [--label <name>...] [--state open|closed|all] [--brief]
  fetch-issues.sh [--repo owner/repo] --issues <spec> [--state open|closed|all] [--brief]

Examples:
  fetch-issues.sh https://github.com/owner/repo/milestone/1
  fetch-issues.sh --repo owner/repo --milestone 1
  fetch-issues.sh --label bug --label backend
  fetch-issues.sh --issues "#2,#3,#5"
  fetch-issues.sh --issues "#2..#5"
  fetch-issues.sh --issues "2..5,8,10..12" --brief

Options:
  --repo <owner/repo>       Target repository (auto-detected from URL or current git repo).
  --milestone <num|title>   Select issues in a milestone (number, title, or URL).
  --label <name>            Select issues matching label (repeatable or comma-separated).
  --issues <spec>           Select explicit issue numbers and/or ranges (e.g. "#2..#5,8").
  --state <open|closed|all> Filter state (default: "open" for --label, "all" for --milestone/--issues).
  --limit <N>               Max issues for --milestone/--label (default: 100).
  --brief                   Omit full issue bodies from JSON output.
  -h, --help                Show this help.
EOF
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

require_cmd gh
require_cmd jq

REPO=""
MODE=""
MILESTONE=""
ISSUES_SPEC=""
STATE=""
LIMIT=100
BRIEF=false
LABELS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --repo)
      [[ $# -ge 2 ]] || die "--repo requires a value"
      REPO="$2"
      shift 2
      ;;
    --milestone)
      [[ $# -ge 2 ]] || die "--milestone requires a value"
      [[ -z "$MODE" || "$MODE" == "milestone" ]] || die "cannot combine --milestone with --$MODE"
      MODE="milestone"
      MILESTONE="$2"
      shift 2
      ;;
    --label)
      [[ $# -ge 2 ]] || die "--label requires a value"
      [[ -z "$MODE" || "$MODE" == "label" ]] || die "cannot combine --label with --$MODE"
      MODE="label"
      IFS=',' read -r -a split_labels <<< "$2"
      for lbl in "${split_labels[@]}"; do
        lbl="${lbl#"${lbl%%[![:space:]]*}"}"
        lbl="${lbl%"${lbl##*[![:space:]]}"}"
        [[ -n "$lbl" ]] && LABELS+=("$lbl")
      done
      shift 2
      ;;
    --issues)
      [[ $# -ge 2 ]] || die "--issues requires a value"
      [[ -z "$MODE" || "$MODE" == "issues" ]] || die "cannot combine --issues with --$MODE"
      MODE="issues"
      ISSUES_SPEC="$2"
      shift 2
      ;;
    --state)
      [[ $# -ge 2 ]] || die "--state requires a value"
      case "$2" in
        open|closed|all) STATE="$2" ;;
        *) die "invalid --state: $2 (expected open, closed, or all)" ;;
      esac
      shift 2
      ;;
    --limit)
      [[ $# -ge 2 ]] || die "--limit requires a value"
      [[ "$2" =~ ^[0-9]+$ && "$2" -gt 0 ]] || die "invalid --limit: $2"
      LIMIT="$2"
      shift 2
      ;;
    --brief)
      BRIEF=true
      shift
      ;;
    https://github.com/*/milestone/*)
      [[ -z "$MODE" ]] || die "unexpected positional milestone URL with --$MODE"
      if [[ "$1" =~ ^https://github\.com/([^/]+/[^/]+)/milestone/([0-9]+)/?$ ]]; then
        [[ -z "$REPO" ]] && REPO="${BASH_REMATCH[1]}"
        MODE="milestone"
        MILESTONE="${BASH_REMATCH[2]}"
      else
        die "could not parse milestone URL: $1"
      fi
      shift
      ;;
    *)
      die "unknown argument: $1 (use --help)"
      ;;
  esac
done

[[ -n "$MODE" ]] || { usage >&2; exit 1; }

# Allow --milestone to also accept a full GitHub milestone URL.
if [[ "$MODE" == "milestone" && "$MILESTONE" =~ ^https://github\.com/([^/]+/[^/]+)/milestone/([0-9]+)/?$ ]]; then
  [[ -z "$REPO" ]] && REPO="${BASH_REMATCH[1]}"
  MILESTONE="${BASH_REMATCH[2]}"
fi

if [[ -z "$REPO" ]]; then
  REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null || true)"
  [[ -n "$REPO" ]] || die "could not auto-detect repository; pass --repo owner/repo"
fi

if [[ -z "$STATE" ]]; then
  if [[ "$MODE" == "label" ]]; then
    STATE="open"
  else
    STATE="all"
  fi
fi

# jq filter to normalize issues and parse Blocked-by / Blocks references.
# Works for both `gh issue list` (state uppercase, labels array of objects) and
# `gh api repos/.../issues/<n>` (state lowercase, html_url).
NORMALIZE_JQ='
# Each reference belongs to the closest keyword before it on its line, or to a
# keyword alone on a line ("## Blocked by") followed by a list. A negated
# keyword ("not blocked by") claims the references after it for neither field.
def parse_deps:
  reduce ((.body // "") | split("\n")[]) as $line (
    {section: "", blocked_by: [], blocks: []};
    ($line
      | gsub("(\\bnot|n.t|\\bno longer)\\s+(blocked\\s+by|blocks?)\\b"; "\u0003"; "i")
      | gsub("\\bblocked\\s+by\\b"; "\u0001"; "i")
      | gsub("\\bblocks\\b"; "\u0002"; "i")) as $marked
    | if ($marked | test("^[\\s#>*_+-]*[\u0001\u0002][\\s:*_]*$")) then
        .section = (if ($marked | contains("\u0001")) then "blocked_by" else "blocks" end)
      elif ($line | test("^\\s*($|#[0-9]|[-*+]\\s|[0-9]+[.)]\\s)")) then .
      else .section = "" end
    | .field = .section
    | reduce ($marked | scan("[\u0001-\u0003]|#[0-9]+")) as $tok (.;
        if $tok == "\u0001" then .field = "blocked_by"
        elif $tok == "\u0002" then .field = "blocks"
        elif $tok == "\u0003" then .field = ""
        elif .field == "" then .
        else .[.field] += [$tok[1:] | tonumber] end)
  )
  | {blocked_by: (.blocked_by | unique), blocks: (.blocks | unique)};
parse_deps as $deps
| {
  number: .number,
  title: .title,
  state: ((.state // "") | ascii_upcase),
  labels: [(.labels // [])[] | .name],
  url: (.url // .html_url),
  blocked_by: $deps.blocked_by,
  blocks: $deps.blocks
} + (if $brief then {} else { body: (.body // "") } end)
'

MILESTONE_JSON="null"
ISSUES_JSON="[]"
SKIPPED_JSON="[]"
SELECTOR=""

case "$MODE" in
  milestone)
    SELECTOR="$MILESTONE"
    if [[ "$MILESTONE" =~ ^[0-9]+$ ]]; then
      MILESTONE_RAW="$(gh api "repos/${REPO}/milestones/${MILESTONE}")"
    else
      MILESTONE_RAW="$(gh api "repos/${REPO}/milestones?state=all&per_page=100" \
        | jq --arg title "$MILESTONE" 'map(select(.title == $title)) | .[0] // empty')"
      [[ -n "$MILESTONE_RAW" ]] || die "milestone not found: $MILESTONE"
    fi
    MILESTONE_TITLE="$(jq -r '.title' <<< "$MILESTONE_RAW")"
    MILESTONE_JSON="$(jq '{number, title, state, open_issues, closed_issues, url: .html_url, description}' <<< "$MILESTONE_RAW")"
    ISSUES_JSON="$(
      gh issue list --repo "$REPO" --milestone "$MILESTONE_TITLE" --state "$STATE" --limit "$LIMIT" \
        --json number,title,state,labels,url,body \
      | jq --argjson brief "$BRIEF" "[.[] | ${NORMALIZE_JQ}] | sort_by(.number)"
    )"
    ;;

  label)
    [[ ${#LABELS[@]} -gt 0 ]] || die "--label requires at least one non-empty label"
    SELECTOR="$(IFS=','; printf '%s' "${LABELS[*]}")"
    LABEL_ARGS=()
    for lbl in "${LABELS[@]}"; do
      LABEL_ARGS+=(--label "$lbl")
    done
    ISSUES_JSON="$(
      gh issue list --repo "$REPO" "${LABEL_ARGS[@]}" --state "$STATE" --limit "$LIMIT" \
        --json number,title,state,labels,url,body \
      | jq --argjson brief "$BRIEF" "[.[] | ${NORMALIZE_JQ}] | sort_by(.number)"
    )"
    ;;

  issues)
    SELECTOR="$ISSUES_SPEC"
    MAX_EXPAND=100
    NUMBERS=()
    SEEN=" "
    # Support comma- or whitespace-separated tokens, with optional # prefixes and a..b ranges.
    CLEAN_SPEC="${ISSUES_SPEC//,/ }"
    HAS_RANGE=false
    for raw_tok in $CLEAN_SPEC; do
      tok="${raw_tok//#/}"
      [[ -n "$tok" ]] || continue
      if [[ "$tok" =~ ^([0-9]+)\.\.([0-9]+)$ ]]; then
        HAS_RANGE=true
        start="${BASH_REMATCH[1]}"
        end="${BASH_REMATCH[2]}"
        (( start > 0 && end >= start )) || die "invalid issue range: $raw_tok"
        (( end - start + 1 <= MAX_EXPAND )) || die "range too large (max $MAX_EXPAND): $raw_tok"
        for (( n = start; n <= end; n++ )); do
          if [[ "$SEEN" != *" $n "* ]]; then
            NUMBERS+=("$n")
            SEEN+="$n "
          fi
        done
      elif [[ "$tok" =~ ^[0-9]+$ && "$tok" -gt 0 ]]; then
        if [[ "$SEEN" != *" $tok "* ]]; then
          NUMBERS+=("$tok")
          SEEN+="$tok "
        fi
      else
        die "invalid issue specifier token: $raw_tok"
      fi
      (( ${#NUMBERS[@]} <= MAX_EXPAND )) || die "too many issues requested (max $MAX_EXPAND)"
    done
    [[ ${#NUMBERS[@]} -gt 0 ]] || die "no valid issue numbers parsed from: $ISSUES_SPEC"
    if [[ "$HAS_RANGE" == true ]]; then
      MODE="range"
    fi

    ISSUES_TMP="$(mktemp)"
    SKIPPED_TMP="$(mktemp)"
    trap 'rm -f "$ISSUES_TMP" "$SKIPPED_TMP"' EXIT
    printf '[]\n' > "$ISSUES_TMP"
    printf '[]\n' > "$SKIPPED_TMP"

    for num in "${NUMBERS[@]}"; do
      if item="$(gh api "repos/${REPO}/issues/${num}" 2>/dev/null)"; then
        if jq -e '.pull_request != null' >/dev/null <<< "$item"; then
          jq --argjson n "$num" '. + [{number: $n, reason: "pull_request"}]' "$SKIPPED_TMP" > "${SKIPPED_TMP}.new"
          mv "${SKIPPED_TMP}.new" "$SKIPPED_TMP"
          continue
        fi
        item_state="$(jq -r '.state | ascii_downcase' <<< "$item")"
        if [[ "$STATE" != "all" && "$item_state" != "$STATE" ]]; then
          jq --argjson n "$num" --arg r "state_${item_state}" '. + [{number: $n, reason: $r}]' "$SKIPPED_TMP" > "${SKIPPED_TMP}.new"
          mv "${SKIPPED_TMP}.new" "$SKIPPED_TMP"
          continue
        fi
        normalized="$(jq --argjson brief "$BRIEF" "${NORMALIZE_JQ}" <<< "$item")"
        jq --argjson entry "$normalized" '. + [$entry]' "$ISSUES_TMP" > "${ISSUES_TMP}.new"
        mv "${ISSUES_TMP}.new" "$ISSUES_TMP"
      else
        jq --argjson n "$num" '. + [{number: $n, reason: "not_found"}]' "$SKIPPED_TMP" > "${SKIPPED_TMP}.new"
        mv "${SKIPPED_TMP}.new" "$SKIPPED_TMP"
      fi
    done

    ISSUES_JSON="$(cat "$ISSUES_TMP")"
    SKIPPED_JSON="$(cat "$SKIPPED_TMP")"
    ;;
esac

OPEN_PRS_JSON="$(
  gh pr list --repo "$REPO" --state open --limit 50 --json number,title,headRefName,url
)"

jq -n \
  --arg mode "$MODE" \
  --arg repo "$REPO" \
  --arg selector "$SELECTOR" \
  --arg state_filter "$STATE" \
  --argjson milestone "$MILESTONE_JSON" \
  --argjson issues "$ISSUES_JSON" \
  --argjson skipped "$SKIPPED_JSON" \
  --argjson open_prs "$OPEN_PRS_JSON" \
  '{
    mode: $mode,
    repo: $repo,
    selector: $selector,
    state_filter: $state_filter,
    milestone: $milestone,
    issue_count: ($issues | length),
    issues: $issues,
    skipped: $skipped,
    open_prs: $open_prs
  }'
