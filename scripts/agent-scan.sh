#!/bin/sh
# Scans skills/ with Snyk Agent Scan, the scanner behind the Snyk column of the
# skills.sh audit that `npx skills add` shows before installing.
# Needs uv and SNYK_TOKEN (https://app.snyk.io/account). CI runs it from
# .github/workflows/agent-scan.yml; keep the options here so the workflow
# rarely changes.
set -eu

cd "$(dirname "$0")/.."

: "${SNYK_TOKEN:?set SNYK_TOKEN to a Snyk API token}"

# Pinned: the CLI output is experimental and may change between versions.
version=0.7.5

# Risks the skills carry by design (they read issues and PR comments, and they
# change branches, issues and agent settings). Comma-separated risk names.
ignore_risks=""

# --ci requires --dangerously-run-mcp-servers. Only skills/ is scanned, and it
# holds no MCP server configs, so no server is started.
set -- scan --ci --dangerously-run-mcp-servers
if [ -n "$ignore_risks" ]; then
  set -- "$@" --ignore-risks "$ignore_risks"
fi

exec uvx "snyk-agent-scan@$version" "$@" skills/
