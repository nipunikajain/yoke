#!/usr/bin/env bash
# Shared by verify.sh and milestone-check.sh. Sourced, not executed.
# Reads the structured tables in docs/PLAN.md. Fields are separated by the ASCII unit
# separator so that empty cells survive `read`.

US=$'\037'

die() { echo "error: $*" >&2; exit 1; }

# plan_awk <mode> [milestone] < PLAN.md
#   claims   id, type, requires, command, provenance   (one line per claim, US-separated)
#   rows     the raw claim rows with whitespace normalised (for change detection)
#   status   milestone id, status                       (from the table whose first header is ID)
#   ledger   change id, claim cell, reason, approver    (from the "Claim changes" table)
#   exceptions  commit, reason, approver                (from the "Audit exceptions" table)
# A table is recognised by its first header cell: Claim, ID, Change or Commit. Header names are
# matched without regard to case and columns are found by name, so tables may carry extra
# columns. A status is lower-cased with emphasis marks removed, so "**Done**" reads as
# "done". Tables inside code fences are examples and are skipped. Write a literal pipe in a
# cell as \|.
plan_awk() {
  awk -v mode="$1" -v ms="${2:-}" -v US="$US" '
    function cells(line, arr,    n, i) {
      gsub(/\\\|/, "\001", line)
      n = split(line, arr, "|")
      for (i = 1; i <= n; i++) { gsub(/\001/, "|", arr[i]); gsub(/^[ \t]+|[ \t]+$/, "", arr[i]) }
      return n
    }
    function clean(x) { gsub(/^`|`$/, "", x); if (x == "-" || x == "—") x = ""; return x }
    function status(x) { x = tolower(x); gsub(/[*_`]/, "", x); gsub(/^[^a-z0-9]+|[ \t]+$/, "", x); return x }
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    /^[ \t]*\|/ {
      n = cells($0, c)
      h = tolower(c[2])
      if (h == "claim" || h == "id" || h == "change" || h == "commit") {
        split("", col)
        for (i = 2; i <= n; i++) if (c[i] != "") col[tolower(c[i])] = i
        table = h
        next
      }
      if (table == "claim" && c[2] ~ /^M[0-9]+-C[0-9]+$/) {
        m = c[2]; sub(/-C[0-9]+$/, "", m)
        if (ms != "" && m != ms) next
        if (mode == "claims")
          print c[2] US c[col["type"]] US c[col["requires"]] US clean(c[col["command"]]) US clean(c[col["provenance"]])
        if (mode == "rows") {
          row = $0; gsub(/\r$/, "", row); gsub(/[ \t]+/, " ", row); sub(/^ /, "", row); sub(/ $/, "", row)
          print row
        }
      }
      if (table == "id" && mode == "status" && c[2] ~ /^M[0-9]+$/ && ("status" in col) && (ms == "" || c[2] == ms))
        print c[2] US status(c[col["status"]])
      if (table == "change" && mode == "ledger" && c[2] != "" && c[2] !~ /^:?-+:?$/)
        print c[2] US c[col["claim"]] US clean(c[col["what changed and why"]]) US clean(c[col["approved by"]])
      if (table == "commit" && mode == "exceptions" && c[2] ~ /^[0-9a-f]+$/)
        print c[2] US clean(c[col["reason"]]) US clean(c[col["approved by"]])
      next
    }
    { table = "" }'
}

# plan_validate <claims-file>: print one line per malformed claim; silent when all are well formed.
plan_validate() {
  awk -F"$US" '
    seen[$1]++ { print $1 ": duplicate claim ID" }
    $2 == "run" {
      if ($3 != "VERIFIED") print $1 ": a run claim must require VERIFIED"
      if ($4 == "") print $1 ": a run claim needs a Command"
      next }
    $2 == "artifact" {
      if ($3 != "RECORDED" && $3 != "VERIFIED") print $1 ": an artifact claim must require RECORDED or VERIFIED"
      if ($5 == "") print $1 ": an artifact claim needs a Provenance file"
      if ($3 == "VERIFIED" && $4 == "") print $1 ": an artifact claim that requires VERIFIED needs a recomputation Command"
      next }
    $2 == "read" {
      if ($3 != "INSPECTED") print $1 ": a read claim must require INSPECTED"
      next }
    { print $1 ": unknown type \"" $2 "\" (use run, artifact or read)" }' "$1"
}

# level_rank <level>: VERIFIED 3, RECORDED 2, INSPECTED 1, anything else 0.
level_rank() {
  case "$1" in
    VERIFIED) echo 3 ;;
    RECORDED) echo 2 ;;
    INSPECTED) echo 1 ;;
    *) echo 0 ;;
  esac
}

# sha256_of <file>
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

# evidence_digest <evidence-file>: digest of the file without its Digest line.
evidence_digest() {
  local tmp
  tmp="$(mktemp)"
  grep -v '^Digest: ' "$1" >"$tmp" || true
  sha256_of "$tmp"
  rm -f "$tmp"
}
