#!/bin/sh
# Public HTTP checks of the installed, same-version native module assets. Never collect private data.
set -eu
umask 077
BASE=http://127.0.0.1:3000
OUT=/data/gitea/public/assets/friendly-frontend-status.json
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for i in $(seq 1 60); do
  if curl -fsS --max-time 3 "$BASE/api/healthz" >/dev/null 2>&1; then break; fi
  sleep 2
done
curl -fsSL --max-time 25 "$BASE/" -o "$TMP/page" || exit 1
grep -oE '<script[^>]+src="[^"]+"' "$TMP/page" | sed -n 's/.*src="\([^"]*\)".*/\1/p' | grep '^/assets/' | sort -u > "$TMP/urls" || true
checked=0; errors=0
while IFS= read -r url; do
  [ -n "$url" ] || continue
  case "$url" in /assets/*.js|/assets/*.js\?*) ;; *) continue;; esac
  checked=$((checked+1))
  type="$(curl -fsS --max-time 30 -o "$TMP/asset" -w '%{content_type}' "$BASE$url")" || { errors=$((errors+1)); continue; }
  case "$type" in *javascript*|*ecmascript*) ;; *) errors=$((errors+1)); continue;; esac
  [ -s "$TMP/asset" ] || errors=$((errors+1))
done < "$TMP/urls"
stage=asset_check_failed
if [ "$checked" -ge 3 ] && [ "$errors" = 0 ]; then stage=assets_verified; fi
# Count only; never expose the template or its private repo names.
directory_rows="$(grep -c 'class="fg-directory-row"' /data/gitea/templates/custom/friendly-repository-directory.tmpl || true)"
jq -cn --arg stage "$stage" --argjson scripts "$checked" --argjson failures "$errors" --argjson rows "$directory_rows" --arg checked_at "$(date -u +%FT%TZ)" '{stage:$stage,scripts_checked:$scripts,asset_failures:$failures,private_directory_rows:$rows,checked_at:$checked_at,browser_initialization_verified:false}' > "$OUT.tmp"
chmod 644 "$OUT.tmp"
mv "$OUT.tmp" "$OUT"
