#!/bin/sh
# Export only before web startup, after verified migration and credential removal.
set -eu
umask 077
[ -n "${FRIENDLY_COLD_EXPORT_ID:-}" ] || exit 0
[ -n "${FRIENDLY_COLD_EXPORT_RECIPIENT:-}" ] || exit 0
case "$FRIENDLY_COLD_EXPORT_ID" in *[!a-zA-Z0-9_.-]*|''|.|..) exit 1;; esac
[ "$FRIENDLY_COLD_EXPORT_RECIPIENT" = "age1kmu02yty6gnrmvyadvlzn4xzusntev4vrf20pap3dx7nwgw9reuq92957z" ] || { echo "Cold export recipient mismatch"; exit 1; }
STATE=/data/github-snapshot-2026-12-01
STATUS=/data/gitea/public/assets/github-snapshot-cold-status.json
MIGRATION=/data/gitea/public/assets/github-snapshot-status.json
[ -s "$STATE/complete" ] && [ -s "$STATE/inventory.json" ] || exit 0
[ ! -e "$STATE/temporary-admin" ] || { echo "Temporary identity cleanup still pending"; exit 1; }
jq -e '.stage=="complete" and .total==86 and .excluded==8 and .verified==86 and .remaining==0 and .needs_review==0' "$MIGRATION" >/dev/null || { echo "Snapshot is not fully verified"; exit 1; }
[ "${GITHUB_SNAPSHOT_ENABLED:-false}" = false ] && [ -z "${GITHUB_SNAPSHOT_TOKEN:-}" ] || { echo "Disable migration and clear temporary GitHub token before export"; exit 1; }
mkdir -p /data/cold-archives
chmod 700 /data/cold-archives
OUT="/data/cold-archives/friendly-git-$FRIENDLY_COLD_EXPORT_ID.tar.gz.age"
publish_verified() {
  [ -s "$OUT" ] && [ -s "$OUT.sha256" ] || return 1
  digest="$(cut -d ' ' -f 1 "$OUT.sha256")"
  printf '%s\n' "$digest" | grep -Eq '^[a-f0-9]{64}$' || return 1
  actual="$(sha256sum "$OUT")" || return 1
  actual="$(printf '%s' "$actual" | cut -d ' ' -f 1)"
  [ "$digest" = "$actual" ] || return 1
  [ "$(head -n 1 "$OUT")" = age-encryption.org/v1 ] || return 1
  bytes="$(wc -c < "$OUT" | tr -d '[:space:]')"
  jq -cn --arg archive "$(basename "$OUT")" --arg sha256 "$digest" --argjson bytes "$bytes" --arg verified_at "$(date -u +%FT%TZ)" '{stage:"ciphertext_verified",repositories:86,excluded:8,archive:$archive,sha256:$sha256,bytes:$bytes,verified_at:$verified_at,checksum_matches:true,restore_tested:false,offline_download_verified:false}' > "$STATUS.tmp"
  chmod 644 "$STATUS.tmp"; mv "$STATUS.tmp" "$STATUS"
}
if [ -e "$OUT" ]; then
  publish_verified || { echo "Existing archive verification failed; refusing to overwrite."; exit 1; }
  exit 0
fi
rm -f "$STATUS"
# Reserve ample free space: do not risk exhausting the live volume.
used_kb="$(du -sk /data | awk '{print $1}')"
available_kb="$(df -Pk /data | awk 'NR==2 {print $4}')"
case "$used_kb:$available_kb" in *[!0-9:]*|:*|*:) exit 1;; esac
[ "$available_kb" -gt "$((used_kb+262144))" ] || { echo "Insufficient free space for safe cold archive"; exit 1; }
TMP="$(mktemp -d)"
tar_pid=
finish() {
  rc=$?
  if [ -n "$tar_pid" ]; then kill "$tar_pid" 2>/dev/null || true; wait "$tar_pid" 2>/dev/null || true; fi
  rm -rf "$TMP"
  rm -f "$OUT.partial" "$OUT.sha256.partial"
  exit "$rc"
}
trap finish EXIT
trap 'exit 1' INT TERM
mkfifo "$TMP/archive.pipe"
# Stream compressed bytes directly into encryption; no plaintext archive is persisted.
tar -C /data --exclude='./cold-archives' -czf "$TMP/archive.pipe" . &
tar_pid=$!
age -r "$FRIENDLY_COLD_EXPORT_RECIPIENT" -o "$OUT.partial" "$TMP/archive.pipe"
wait "$tar_pid"
tar_pid=
[ -s "$OUT.partial" ] || exit 1
chmod 600 "$OUT.partial"
digest="$(sha256sum "$OUT.partial")"
digest="$(printf '%s' "$digest" | cut -d ' ' -f 1)"
printf '%s  %s\n' "$digest" "$(basename "$OUT")" > "$OUT.sha256.partial"
chmod 600 "$OUT.sha256.partial"
mv "$OUT.partial" "$OUT"
mv "$OUT.sha256.partial" "$OUT.sha256"
publish_verified
echo "Encrypted offline archive created and ciphertext checksum verified."
