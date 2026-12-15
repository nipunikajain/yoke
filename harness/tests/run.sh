#!/usr/bin/env bash
# Plain-bash regression tests for the harness. No framework; needs bash, git, jq and make.
#   harness/tests/run.sh            run everything
#   harness/tests/run.sh adopt      run tests whose name contains "adopt"
# Each test_*.sh file defines test_* functions. Every test runs in its own subshell with
# `set -e`, inside a fresh temp directory ($T) that is removed afterwards. Nothing touches
# the real repository: tests work on a committed copy of the working tree (see mk_source).
set -u
here="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$here/../.." && pwd)"
export REPO
# shellcheck source=harness/tests/helpers.sh
. "$here/helpers.sh"
for f in "$here"/test_*.sh; do
  # shellcheck disable=SC1090
  . "$f"
done

filter="${1:-}"
pass=0
fail=0
failed=""
for t in $(declare -F | awk '{print $3}' | grep '^test_' | LC_ALL=C sort); do
  case "$t" in *"$filter"*) ;; *) continue ;; esac
  T="$(mktemp -d)"
  export T
  out="$( (set -e; cd "$T"; "$t") 2>&1)"
  rc=$?
  if [ "$rc" = 0 ]; then
    pass=$((pass + 1))
    echo "ok    $t"
  else
    fail=$((fail + 1))
    failed="$failed $t"
    echo "FAIL  $t"
    printf '%s\n' "$out" | tail -15 | sed 's/^/      /'
  fi
  rm -rf "$T"
done
echo "$pass passed, $fail failed"
if [ "$fail" != 0 ]; then
  echo "failed:$failed"
  exit 1
fi
if [ "$pass" = 0 ]; then
  echo "no tests matched '$filter'"
  exit 1
fi
