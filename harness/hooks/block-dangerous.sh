#!/usr/bin/env bash
# PreToolUse hook for shell commands. Works for Claude Code (tool_name "Bash") and
# Codex (tool_name "Bash"/"shell"). Reads the hook payload on stdin, exits 2 to block.
# Blocking reason goes to stderr (shown to the agent).
set -u
deny() { echo "BLOCKED by harness/hooks/block-dangerous.sh: $1" >&2; exit 2; }

# Fail closed: a command that cannot be read cannot be checked.
payload="$(cat)"
command -v jq >/dev/null 2>&1 ||
  deny "jq is not installed, so no command can be checked. Install it (macOS: brew install jq; Debian/Ubuntu: apt install jq)"
cmd="$(printf '%s' "$payload" | jq -er 'if type == "object" then (.tool_input.command // "" | if type == "array" then join(" ") else tostring end) else error("payload is not an object") end' 2>/dev/null)" ||
  deny "could not parse the hook payload, so the command was not checked"
[ -z "$cmd" ] && exit 0

# Destructive filesystem
echo "$cmd" | grep -Eq '(^|[;&| ])rm[[:space:]]+(-[a-zA-Z]*r[a-zA-Z]*f|-[a-zA-Z]*f[a-zA-Z]*r)[[:space:]]+(/|~|\$HOME|\.\.|\*)([[:space:]]|$)' \
  && deny "recursive delete of root/home/parent/glob"
echo "$cmd" | grep -Eq '(^|[;&| ])(mkfs|dd[[:space:]]+if=|:\(\)\{ :\|:& \};:)' && deny "disk/fork-bomb pattern"

# Git history rewrites and force pushes to protected branches
echo "$cmd" | grep -Eq 'git[[:space:]]+push[[:space:]].*(--force|-f)([[:space:]]|$).*(main|master)' && deny "force push to main/master"
echo "$cmd" | grep -Eq 'git[[:space:]]+push[[:space:]].*(main|master).*(--force|-f)([[:space:]]|$)' && deny "force push to main/master"
echo "$cmd" | grep -Eq 'git[[:space:]]+(reset[[:space:]]+--hard|clean[[:space:]]+-[a-zA-Z]*f|checkout[[:space:]]+--[[:space:]]+\.)' && deny "git command that discards uncommitted work; ask the human"
echo "$cmd" | grep -Eq 'git[[:space:]]+branch[[:space:]]+-D' && deny "forced branch delete"

# Secrets to stdout
echo "$cmd" | grep -Eq '(cat|echo|printenv|env)[[:space:]].*(\.env([[:space:]]|$)|API_KEY|SECRET|TOKEN)' && deny "would print secrets; read the variable name only"

# Paid compute / publishing without a human
echo "$cmd" | grep -Eq '(^|[;&| ])(modal[[:space:]]+(run|deploy)|gh[[:space:]]+release[[:space:]]+create|npm[[:space:]]+publish|twine[[:space:]]+upload)' \
  && deny "spends money or publishes; the human runs this"

exit 0
