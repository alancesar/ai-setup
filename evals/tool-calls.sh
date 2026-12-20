#!/bin/sh
# Summarize tool calls and token use in a Claude Code transcript: stream-json
# from `claude -p --output-format stream-json --verbose` (what run-triggers.sh
# saves) or a session .jsonl. Use it to grade capability cases that limit tool
# calls, and to compare the same case across agent versions. Read-only.
#
# Usage: evals/tool-calls.sh <transcript.jsonl> [name-prefix]
#   name-prefix  count only tools whose name starts with it (e.g. mcp__paper__)
#
# Output: one "<count> <tool>" line per tool, most used first, then TOTAL,
# TOKENS, and (when the transcript has a result event) RESULT lines. TOKENS and
# RESULT always cover the whole run, whatever the prefix.
set -eu

[ $# -ge 1 ] || { sed -n '2,12p' "$0"; exit 1; }
LOG=$1
PREFIX=${2:-}

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq not installed" >&2; exit 1; }
[ -f "$LOG" ] || { echo "ERROR: no such file: $LOG" >&2; exit 1; }

# Transcripts captured with 2>&1 can hold non-JSON lines; skip them.
objs() { jq -cR 'fromjson? // empty' "$LOG"; }

# Tool calls, deduplicated by id: stream-json can repeat a message per block.
objs | jq -rs --arg p "$PREFIX" '
  [ .[] | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use")
    | select(.name | startswith($p)) ] | unique_by(.id) as $calls
  | ($calls | group_by(.name) | map({n: length, name: .[0].name}) | sort_by(-.n) | .[] | "\(.n) \(.name)"),
    "TOTAL: \($calls | length) tool call(s)"'

# Token use per assistant message, deduplicated by message id.
objs | jq -rs '
  ([ .[] | select(.type == "assistant") | .message | select(.usage != null) ] | unique_by(.id // tojson)) as $m
  | def total(f): $m | map(.usage | f // 0) | add // 0;
  "TOKENS: input \(total(.input_tokens)), cache read \(total(.cache_read_input_tokens)), cache write \(total(.cache_creation_input_tokens)), output \(total(.output_tokens))",
  ([ .[] | select(.type == "result") ] | last
    | select(. != null)
    | "RESULT: cost $\(.total_cost_usd // "?"), turns \(.num_turns // "?"), duration \((.duration_ms // 0) / 1000)s")'
