#!/usr/bin/env bash
# Turn on the milestone gate (harness/githooks/commit-msg) without disturbing existing hooks.
#   install-githook.sh [--check] [repo-root]
# Sets core.hooksPath only when the repository has no hooks path, no hook manager and no
# active hook. Otherwise it changes nothing and prints the one line to add by hand.
# --check changes nothing and prints "ok ..." or "WARN ...". It says ok only when a
# commit-msg hook that git will actually run calls the gate.
set -euo pipefail
check=0
if [ "${1:-}" = "--check" ]; then
  check=1
  shift
fi
cd "${1:-.}"
want=harness/githooks
line='harness/bin/milestone-check.sh commit-msg "$1" || exit 1'

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "WARN: not a git repository; the milestone gate is not installed"
  exit 0
fi
top="$(git rev-parse --show-toplevel)"
cur="$(git config --get core.hooksPath || true)"
hooks="$(git rev-parse --git-path hooks)"
# The same directory may be written as ./harness/githooks, with a trailing slash, or in full.
norm="${cur#./}"
norm="${norm%/}"
norm="${norm#"$top"/}"

# calls_gate <hook-file>: git will run it, and a line that is not a comment calls the gate.
calls_gate() { [ -x "$1" ] && grep -Eqs '^[^#]*milestone-check\.sh' "$1"; }

if [ "$norm" = "$want" ]; then
  if calls_gate "$want/commit-msg"; then
    echo "ok: milestone gate installed (core.hooksPath = $cur)"
  else
    echo "WARN: core.hooksPath points at $want, but $want/commit-msg is missing or not executable (run: make yoke-setup)"
  fi
  exit 0
fi
# Someone else's commit-msg hook that already calls the gate counts as installed.
if calls_gate "${cur:-$hooks}/commit-msg"; then
  echo "ok: milestone gate called from your own commit-msg hook"
  exit 0
fi
case "$norm" in .husky*)
  if calls_gate .husky/commit-msg; then
    echo "ok: milestone gate called from .husky/commit-msg"
    exit 0
  fi
  ;;
esac

reason=""
if [ -n "$cur" ]; then
  reason="core.hooksPath is already set to $cur"
else
  for m in .husky .pre-commit-config.yaml lefthook.yml lefthook.yaml .lefthook.yml .lefthook.yaml; do
    if [ -e "$m" ]; then
      reason="a hook manager is configured ($m)"
      break
    fi
  done
  if [ -z "$reason" ] && [ -n "$(find "$hooks" -maxdepth 1 -type f ! -name '*.sample' 2>/dev/null | head -1)" ]; then
    reason="existing hooks in $hooks would stop running"
  fi
fi

if [ -n "$reason" ]; then
  echo "WARN: milestone gate NOT installed: $reason. Nothing was changed."
  echo "  To enable it, add this line to your commit-msg hook:"
  echo "    $line"
  exit 0
fi
if [ "$check" = 1 ]; then
  echo "WARN: milestone gate not installed (run: make yoke-setup)"
  exit 0
fi
chmod +x "$want/commit-msg"
git config core.hooksPath "$want"
echo "ok: milestone gate installed (core.hooksPath = $want)"
