#!/usr/bin/env bash
# Run an expensive or non-deterministic command once and write its provenance, so a later
# verification can mark the claim RECORDED without repeating the run.
#
#   harness/bin/record-run.sh <claim-id> <provenance.json> <artifact>... -- <command> [args...]
#
# Records: the claim, the command line, the commit it ran at, start and end time, exit code,
# who ran it, and the SHA-256 of each artifact after the run. Commit the provenance file
# (and the artifacts, if they are small enough) before verifying.
#
# The command line is stored as typed and will be committed. Pass credentials through the
# environment, never as arguments. As a last line of defence a command line containing an
# obvious credential word (api key, secret, password, bearer, access token, user:pass@ URL)
# is refused; this is a simple pattern, it will miss others, and it is no substitute for
# reading what you are about to commit. The runner is recorded as "local" unless YOKE_RUNNER
# names a job or machine; no username or hostname is stored by default.
# This script starts whatever you give it: paid compute is the owner's decision.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=harness/bin/lib-plan.sh
. "$here/lib-plan.sh"

usage() {
  sed -n '5p' "$0" | sed 's/^# *//' >&2
  exit 1
}
claim="${1:-}"
out="${2:-}"
[[ "$claim" =~ ^M[0-9]+-C[0-9]+$ ]] || usage
[ -n "$out" ] || usage
shift 2
artifacts=()
while [ $# -gt 0 ] && [ "$1" != "--" ]; do
  artifacts+=("$1")
  shift
done
[ "${1:-}" = "--" ] && [ $# -gt 1 ] && [ "${#artifacts[@]}" -gt 0 ] || usage
shift
command -v jq >/dev/null 2>&1 || die "jq is required"
cd "$(git rev-parse --show-toplevel)"

cmdline="$*"
if printf '%s' "$cmdline" | grep -Eiq '(api[_-]?key|secret|password|passwd|credential|bearer|access[_-]?token|auth[_-]?token|://[^/ @]+:[^/ @]+@)'; then
  die "the command line looks like it carries a credential. Pass it through the environment instead; the command line is stored and committed"
fi
[ -z "$(git status --porcelain -- . ':(exclude)docs' ':(exclude)README.md')" ] ||
  die "uncommitted changes outside docs/. Commit first, so the run can name the exact commit it used"
commit="$(git rev-parse HEAD)"
runner="${YOKE_RUNNER:-local}"
# Check the artifact paths before the run, so a typo cannot waste it.
for a in "${artifacts[@]}"; do
  case "$a" in /* | *..*) die "artifact paths must be relative to the repository root: $a" ;; esac
done

started="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
set +e
"$@"
rc=$?
set -e
ended="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

list="[]"
for a in "${artifacts[@]}"; do
  [ -f "$a" ] || die "artifact $a does not exist after the run (exit code $rc)"
  list="$(jq -c --arg p "$a" --arg h "$(sha256_of "$a")" '. + [{path: $p, sha256: $h}]' <<<"$list")"
done
mkdir -p "$(dirname "$out")"
jq -n --arg claim "$claim" --arg command "$cmdline" --arg commit "$commit" --arg started "$started" \
  --arg ended "$ended" --argjson exit_code "$rc" --arg runner "$runner" --argjson artifacts "$list" \
  '{claim: $claim, command: $command, commit: $commit, started: $started, ended: $ended, exit_code: $exit_code, runner: $runner, artifacts: $artifacts}' >"$out"
echo "recorded $claim: exit code $rc, ${#artifacts[@]} artifact(s) -> $out"
exit "$rc"
