#!/usr/bin/env bash
set -euo pipefail

log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
"$@" >"$log" 2>&1 || status=$?
cat "$log"

if ((status != 0)); then
  diagnostic=$(grep -i -E -A 3 'error|failed|exception|what went wrong|issues found|\[E\]' "$log" | tail -n 24 || true)
  if [[ -z "$diagnostic" ]]; then
    diagnostic=$(tail -n 20 "$log")
  fi
  diagnostic=${diagnostic//%/%25}
  diagnostic=${diagnostic//$'\r'/%0D}
  diagnostic=${diagnostic//$'\n'/%0A}
  printf '::error title=Flutter command failed::%s\n' "$diagnostic"
fi
exit "$status"
