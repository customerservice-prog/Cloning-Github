#!/bin/sh
# Lightweight pattern check. This is not a substitute for full secret scanning.
# Only filenames are reported; matching secret values are never printed.
set -eu
pattern='-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----|AKIA[A-Z0-9]{16}|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{80,}|sk_live_[A-Za-z0-9]{20,}'
out="$(mktemp)"
trap 'rm -f "$out"' EXIT
rc=0
git grep -I -l -E -e "$pattern" HEAD -- . ':!scripts/secret-check.sh' >"$out" || rc=$?
if [ "$rc" -eq 0 ]; then
  echo "Potential credential patterns found in these files:"
  cat "$out"
  exit 1
fi
if [ "$rc" -ne 1 ]; then exit "$rc"; fi
echo "No matching high-confidence credential patterns in tracked HEAD files."
