#!/usr/bin/env bash
# Read-only helper for the milestone-runner skill.
# Fetches GitHub issues by milestone (URL/number/title), label(s), explicit
# issue numbers, or inclusive issue ranges — or parses a local Markdown task
# file (such as TODO.md or ROADMAP.md) — alongside open PRs and parsed
# Blocked-by / Blocks dependency links.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  fetch-issues.sh <github-milestone-url> [--state open|closed|all] [--brief]
  fetch-issues.sh [--repo owner/repo] --milestone <number|title> [--state open|closed|all] [--brief]
  fetch-issues.sh [--repo owner/repo] --label <name> [--label <name>...] [--state open|closed|all] [--brief]
  fetch-issues.sh [--repo owner/repo] --issues <spec> [--state open|closed|all] [--brief]
  fetch-issues.sh --file <path.md> [--section <heading>] [--state open|closed|all] [--brief]
  fetch-issues.sh <path.md> [--section <heading>] [--state open|closed|all] [--brief]

Examples:
  fetch-issues.sh https://github.com/owner/repo/milestone/1
  fetch-issues.sh --repo owner/repo --milestone 1
  fetch-issues.sh --label bug --label backend
  fetch-issues.sh --issues "#2,#3,#5"
  fetch-issues.sh --issues "#2..#5"
  fetch-issues.sh --issues "2..5,8,10..12" --brief
  fetch-issues.sh --file TODO.md
  fetch-issues.sh ROADMAP.md --section "Phase 2" --state open

Options:
  --repo <owner/repo>       Target repository (auto-detected from URL or current git repo).
  --milestone <num|title>   Select issues in a milestone (number, title, or URL).
  --label <name>            Select issues matching label (repeatable or comma-separated).
  --issues <spec>           Select explicit issue numbers and/or ranges (e.g. "#2..#5,8").
  --file <path.md>          Read tasks from a Markdown file (e.g. TODO.md, ROADMAP.md).
  --section <heading>       Filter --file tasks to a Markdown heading (case-insensitive).
  --state <open|closed|all> Filter state (default: "open" for --label, "all" for others).
  --limit <N>               Max issues for --milestone/--label (default: 100).
  --brief                   Omit full item bodies from JSON output.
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

require_cmd jq

REPO=""
MODE=""
MILESTONE=""
ISSUES_SPEC=""
FILE_PATH=""
SECTION=""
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
    --file)
      [[ $# -ge 2 ]] || die "--file requires a path"
      [[ -z "$MODE" || "$MODE" == "file" ]] || die "cannot combine --file with --$MODE"
      MODE="file"
      FILE_PATH="$2"
      shift 2
      ;;
    --section)
      [[ $# -ge 2 ]] || die "--section requires a heading"
      SECTION="$2"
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
    *.md|*.markdown)
      [[ -z "$MODE" ]] || die "unexpected positional file with --$MODE"
      MODE="file"
      FILE_PATH="$1"
      shift
      ;;
    *)
      die "unknown argument: $1 (use --help)"
      ;;
  esac
done

[[ -n "$MODE" ]] || { usage >&2; exit 1; }

if [[ -n "$SECTION" && "$MODE" != "file" ]]; then
  die "--section can only be used with --file"
fi

if [[ "$MODE" != "file" ]]; then
  require_cmd gh
fi

# Allow --milestone to also accept a full GitHub milestone URL.
if [[ "$MODE" == "milestone" && "$MILESTONE" =~ ^https://github\.com/([^/]+/[^/]+)/milestone/([0-9]+)/?$ ]]; then
  [[ -z "$REPO" ]] && REPO="${BASH_REMATCH[1]}"
  MILESTONE="${BASH_REMATCH[2]}"
fi

if [[ -z "$REPO" ]]; then
  if command -v gh >/dev/null 2>&1; then
    REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null || true)"
  fi
  if [[ -z "$REPO" ]]; then
    if [[ "$MODE" == "file" ]]; then
      REPO="$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")"
    else
      die "could not auto-detect repository; pass --repo owner/repo"
    fi
  fi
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
def parse_refs($re):
  [ ((.body // "") | split("\n")[] | select(test($re; "i")) | scan("#([0-9]+)") | .[0] | tonumber) ] | unique;
{
  number: .number,
  title: .title,
  state: ((.state // "") | ascii_upcase),
  labels: [(.labels // [])[] | .name],
  url: (.url // .html_url),
  blocked_by: parse_refs("blocked[[:space:]]+by"),
  blocks: parse_refs("(^|[^a-zA-Z])blocks([[:space:]:#]|$)"),
} + (if $brief then {} else { body: (.body // "") } end)
'

# jq filter to parse Markdown task lists (GFM checkboxes first, plain lists as
# fallback) while ignoring fenced code blocks and honoring optional --section.
PARSE_MD_JQ='
def indent_len($s): ($s | gsub("\t"; "  ") | length);
def trim_blanks:
  . as $arr
  | (reduce range(0; length) as $i (-1; if . == -1 and ($arr[$i] | test("[^ \t]")) then $i else . end)) as $first
  | (reduce range(0; length) as $i (-1; if ($arr[$i] | test("[^ \t]")) then $i else . end)) as $last
  | if $first == -1 then [] else $arr[$first:($last + 1)] end;
def parse_refs($text; $re):
  [ ($text | split("\n")[] | select(test($re; "i")) | scan("(?:#|item[ \t]+)([0-9]+)"; "i") | .[0] | tonumber) ] | unique;
def collect_items($lines; $re; $has_mark):
  ([ $lines[] | select(.in_scope and (.is_heading | not))
     | .text | capture($re) | indent_len(.indent) ] | min) as $min_indent
  | reduce $lines[] as $ln (
      { items: [], cur: null };
      if ($ln.in_scope | not) or $ln.is_heading then
        (if .cur != null then .items += [.cur] | .cur = null else . end)
      else
        ([$ln.text | capture($re)] | .[0]) as $m
        | if $m != null and indent_len($m.indent) == $min_indent then
            (if .cur != null then .items += [.cur] else . end)
            | .cur = {
                line: $ln.line,
                section: $ln.section,
                mark: (if $has_mark then $m.mark else " " end),
                title: ($m.title | sub("[ \t]+$"; "")),
                body_lines: []
              }
          elif .cur != null then
            if ($ln.text | test("^[ \t]*$")) then
              .cur.body_lines += [""]
            elif indent_len(($ln.text | capture("^(?<ws>[ \t]*)").ws)) > $min_indent then
              .cur.body_lines += [$ln.text]
            else
              .items += [.cur] | .cur = null
            end
          else
            .
          end
      end
    )
  | (if .cur != null then .items += [.cur] else . end)
  | .items;

(split("\n") | to_entries | map({ line: (.key + 1), text: (.value | sub("\r$"; "")) })) as $raw
| (reduce $raw[] as $ln (
    { fence: null, section: "", in_target: ($section == ""), target_level: 0, matched: ($section == ""), out: [] };
    if .fence != null then
      (.fence.ch) as $ch | (.fence.len) as $fl
      | if ($ln.text | test("^ {0,3}" + $ch + "{" + ($fl | tostring) + ",}[ \t]*$")) then
          .fence = null
          | .out += [$ln + { section: .section, is_heading: false, in_scope: false }]
        else
          .out += [$ln + { section: .section, is_heading: false, in_scope: false }]
        end
    else
      ([$ln.text | capture("^ {0,3}(?<f>`{3,}|~{3,})")] | .[0]) as $fm
      | if $fm != null then
          .fence = { ch: ($fm.f[0:1]), len: ($fm.f | length) }
          | .out += [$ln + { section: .section, is_heading: false, in_scope: false }]
        else
          ([$ln.text | capture("^(?<hashes>#{1,6})[ \t]+(?<h>.+?)[ \t]*#*[ \t]*$")] | .[0]) as $hm
          | if $hm != null then
              ($hm.hashes | length) as $lvl
              | ($hm.h | sub("[ \t]+$"; "")) as $h
              | .section = $h
              | (if $section != "" then
                   if (.in_target | not) and (($h | ascii_downcase) == ($section | ascii_downcase)) then
                     .in_target = true | .target_level = $lvl | .matched = true
                   elif .in_target and $lvl <= .target_level then
                     if (($h | ascii_downcase) == ($section | ascii_downcase)) then
                       .in_target = true | .target_level = $lvl | .matched = true
                     else
                       .in_target = false | .target_level = 0
                     end
                   else
                     .
                   end
                 else
                   .
                 end)
              | .out += [$ln + { section: .section, is_heading: true, in_scope: .in_target }]
            else
              .out += [$ln + { section: .section, is_heading: false, in_scope: .in_target }]
            end
        end
    end
  )) as $scan
| "^(?<indent>[ \t]*)(?:[-*+]|[0-9]+[.)])[ \t]+\\[(?<mark>[ xX~])\\][ \t]+(?<title>.+)$" as $cb_re
| "^(?<indent>[ \t]*)(?:[-*+]|[0-9]+[.)])[ \t]+(?<title>.+)$" as $list_re
| (any($scan.out[]; .in_scope and (.is_heading | not) and (.text | test($cb_re)))) as $has_cb
| (any($scan.out[]; .in_scope and (.is_heading | not) and (.text | test($list_re)))) as $has_list
| (if $has_cb then
     { fmt: "checkbox", items: collect_items($scan.out; $cb_re; true) }
   elif $has_list then
     { fmt: "list", items: collect_items($scan.out; $list_re; false) }
   else
     { fmt: "unstructured", items: [] }
   end) as $parsed
| ($parsed.items | to_entries | map(
    (.key + 1) as $num
    | .value as $it
    | ($it.body_lines | trim_blanks | join("\n")) as $body
    | ($it.title + "\n" + $body) as $full_text
    | {
        number: $num,
        title: $it.title,
        mark: $it.mark,
        state: (if $it.mark == " " then "OPEN" elif $it.mark == "~" then "CANCELLED" else "CLOSED" end),
        labels: [],
        url: ($file + ":" + ($it.line | tostring)),
        line: $it.line,
        section: $it.section,
        blocked_by: parse_refs($full_text; "blocked[[:space:]]+by"),
        blocks: parse_refs($full_text; "(^|[^a-zA-Z])blocks([[:space:]:#]|$)"),
        body: $body
      }
  )) as $all
| {
    section_matched: $scan.matched,
    source_format: $parsed.fmt,
    issues: [
      $all[]
      | select(.state != "CANCELLED")
      | select($state == "all" or (.state | ascii_downcase) == $state)
      | del(.mark)
      | if $brief then del(.body) else . end
    ],
    skipped: [
      $all[]
      | if .state == "CANCELLED" then
          { number: .number, line: .line, title: .title, reason: "cancelled" }
        elif $state != "all" and (.state | ascii_downcase) != $state then
          { number: .number, line: .line, title: .title, reason: ("state_" + (.state | ascii_downcase)) }
        else
          empty
        end
    ]
  }
'

MILESTONE_JSON="null"
FILE_JSON="null"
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

  file)
    [[ -f "$FILE_PATH" ]] || die "file not found: $FILE_PATH"
    SELECTOR="$FILE_PATH"
    [[ -n "$SECTION" ]] && SELECTOR="${FILE_PATH}#${SECTION}"

    FILE_TRACKED=false
    if git ls-files --error-unmatch "$FILE_PATH" >/dev/null 2>&1; then
      FILE_TRACKED=true
    fi

    PARSED_MD="$(
      jq -Rs \
        --arg section "$SECTION" \
        --arg state "$STATE" \
        --arg file "$FILE_PATH" \
        --argjson brief "$BRIEF" \
        "${PARSE_MD_JQ}" "$FILE_PATH"
    )"

    if [[ -n "$SECTION" && "$(jq -r '.section_matched' <<< "$PARSED_MD")" != "true" ]]; then
      die "section not found in $FILE_PATH: $SECTION"
    fi

    SOURCE_FORMAT="$(jq -r '.source_format' <<< "$PARSED_MD")"
    ISSUES_JSON="$(jq '.issues' <<< "$PARSED_MD")"
    SKIPPED_JSON="$(jq '.skipped' <<< "$PARSED_MD")"
    FILE_JSON="$(
      jq -n \
        --arg path "$FILE_PATH" \
        --arg section "$SECTION" \
        --arg source_format "$SOURCE_FORMAT" \
        --argjson tracked "$FILE_TRACKED" \
        '{
          path: $path,
          section: (if $section == "" then null else $section end),
          source_format: $source_format,
          tracked: $tracked
        }'
    )"
    ;;
esac

if [[ "$MODE" == "file" ]]; then
  if command -v gh >/dev/null 2>&1 && [[ "$REPO" == */* ]]; then
    OPEN_PRS_JSON="$(
      gh pr list --repo "$REPO" --state open --limit 50 --json number,title,headRefName,url 2>/dev/null || printf '[]\n'
    )"
  else
    OPEN_PRS_JSON="[]"
  fi
else
  OPEN_PRS_JSON="$(
    gh pr list --repo "$REPO" --state open --limit 50 --json number,title,headRefName,url
  )"
fi

jq -n \
  --arg mode "$MODE" \
  --arg repo "$REPO" \
  --arg selector "$SELECTOR" \
  --arg state_filter "$STATE" \
  --argjson milestone "$MILESTONE_JSON" \
  --argjson file "$FILE_JSON" \
  --argjson issues "$ISSUES_JSON" \
  --argjson skipped "$SKIPPED_JSON" \
  --argjson open_prs "$OPEN_PRS_JSON" \
  '{
    mode: $mode,
    repo: $repo,
    selector: $selector,
    state_filter: $state_filter,
    milestone: $milestone,
    file: $file,
    issue_count: ($issues | length),
    issues: $issues,
    skipped: $skipped,
    open_prs: $open_prs
  } | if .file == null then del(.file) else . end'
