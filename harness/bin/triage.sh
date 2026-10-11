#!/usr/bin/env bash
# Headless example: pipe a log into an agent and get a one-line JSON verdict.
#   harness/bin/triage.sh build.log            # uses Claude Code (claude -p)
#   AGENT=codex harness/bin/triage.sh build.log # uses Codex (codex exec)
set -euo pipefail
log="${1:?usage: triage.sh <logfile>}"
prompt='Summarize this failure in one sentence and name the most likely root cause file. Output JSON: {"summary": "...", "file": "..."}'
case "${AGENT:-claude}" in
  claude) cat "$log" | claude -p "$prompt" --output-format json --allowedTools Read | jq -r '.result' ;;
  codex)  cat "$log" | codex exec --json "$prompt" 2>/dev/null | jq -r 'select(.type=="item.completed" and .item.type=="agent_message") | .item.text' | tail -1 ;;
  *) echo "AGENT must be claude or codex" >&2; exit 1 ;;
esac
