#!/bin/sh
# Check the new gateway privately before changing Railway ingress. Do not download backup bytes.
set -eu
BASE=http://127.0.0.1:3001
OUT=/data/gitea/public/assets/friendly-cold-gateway-status.json
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for i in $(seq 1 90); do
 if curl -fsS --max-time 3 "$BASE/api/healthz" >/dev/null 2>&1; then break; fi
 sleep 2
done
native=false; archive=false; guest=false; invalid=false; marker=false
if curl -fsS --max-time 8 "$BASE/api/healthz" >/dev/null; then native=true; fi
if curl -fsS --max-time 8 "$BASE/friendly-cold-download-health.json" | jq -e '.stage=="download_route_ready" and .bytes==4162907768 and .sha256=="aa83c12fdf4d5fa259d8bfc858b71c7d91360ea68325d102a30ce21212b1b807"' >/dev/null; then archive=true; fi
code="$(curl -sS --max-time 8 -o "$TMP/guest" -D "$TMP/headers" -w '%{http_code}' -H 'Range: bytes=0-0' "$BASE/cold-storage/download" || true)"
if [ "$code" = 303 ] && grep -qi '^location: /user/login' "$TMP/headers" && ! grep -qi '^content-disposition:' "$TMP/headers"; then guest=true; fi
code="$(curl -sS --max-time 8 -o "$TMP/invalid" -w '%{http_code}' -H 'Cookie: friendly_git_session=invalid-test-session' "$BASE/cold-storage/download" || true)"
if [ "$code" = 403 ]; then invalid=true; fi
if curl -fsSL --max-time 10 "$BASE/" -o "$TMP/home" && ! grep -q '<meta name="friendly-cold-download-owner" content="authorized-owner-v1">' "$TMP/home"; then marker=true; fi
stage=needs_review
if [ "$native:$archive:$guest:$invalid:$marker" = true:true:true:true:true ]; then stage=gateway_verified; fi
jq -cn --arg stage "$stage" --argjson native "$native" --argjson archive "$archive" --argjson guest "$guest" --argjson invalid "$invalid" --argjson marker "$marker" '{stage:$stage,native_health:$native,archive_available:$archive,anonymous_download_blocked:$guest,invalid_session_blocked:$invalid,guest_marker_absent:$marker,authenticated_browser_transfer_verified:false}' > "$OUT.tmp"
chmod 644 "$OUT.tmp"
mv "$OUT.tmp" "$OUT"
