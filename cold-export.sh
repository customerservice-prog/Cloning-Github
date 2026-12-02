#!/bin/sh
# Run only at startup, before the web server/worker, with the owner's public age recipient.
set -eu
umask 077
[ -n "${FRIENDLY_COLD_EXPORT_ID:-}" ] || exit 0
[ -n "${FRIENDLY_COLD_EXPORT_RECIPIENT:-}" ] || exit 0
case "$FRIENDLY_COLD_EXPORT_ID" in *[!a-zA-Z0-9_.-]*|''|.|..) exit 1;; esac
case "$FRIENDLY_COLD_EXPORT_RECIPIENT" in age1*) ;; *) echo "Use a valid age public recipient"; exit 1;; esac
STATE=/data/github-snapshot-2026-12-01
[ -s "$STATE/complete" ] || { echo "Cold export not created: snapshot migration is incomplete."; exit 0; }
[ -s "$STATE/inventory.json" ] || exit 1
STATUS=/data/gitea/public/assets/github-snapshot-cold-status.json
MIGRATION=/data/gitea/public/assets/github-snapshot-status.json
# Refuse a stale/incomplete migration marker. All eight owner exclusions must be accounted for.
jq -e '.stage=="complete" and .total==86 and .excluded==8 and .verified==86 and .remaining==0 and .needs_review==0' "$MIGRATION" >/dev/null || { echo "Verified repository inventory is not complete."; exit 1; }
mkdir -p /data/cold-archives
chmod 700 /data/cold-archives
OUT="/data/cold-archives/friendly-git-$FRIENDLY_COLD_EXPORT_ID.tar.gz.age"
publish_verified() {
  [ -s "$OUT" ] && [ -s "$OUT.sha256" ] || return 1
  # Validate the actual ciphertext against its stored checksum. Reject malformed checksum paths.
  digest="$(cut -d ' ' -f 1 "$OUT.sha256")"
  printf '%s' "$digest" | grep -Eq '^[a-f0-9]{64}
# Export actual complete volume while the web server is not running. No plaintext tar on disk.
# Tar failure must not be masked by a successful encryption exit.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; rm -f "$OUT.partial"' EXIT
mkfifo "$TMP/archive.pipe"
tar -C /data --exclude='./cold-archives' -czf "$TMP/archive.pipe" . &
tar_pid=$!
if ! age -r "$FRIENDLY_COLD_EXPORT_RECIPIENT" -o "$OUT.partial" "$TMP/archive.pipe"; then kill "$tar_pid" 2>/dev/null || true; wait "$tar_pid" 2>/dev/null || true; exit 1; fi
wait "$tar_pid"
[ -s "$OUT.partial" ] || exit 1
mv "$OUT.partial" "$OUT"
(cd /data/cold-archives && sha256sum "$(basename "$OUT")") > "$OUT.sha256"
chmod 600 "$OUT" "$OUT.sha256"
publish_verified
echo "Encrypted offline archive created and ciphertext checksum verified in /data/cold-archives."
 || return 1
  actual="$(sha256sum "$OUT")" || return 1
  actual="$(printf '%s' "$actual" | cut -d ' ' -f 1)"
  [ "$digest" = "$actual" ] || return 1
  [ "$(head -n 1 "$OUT")" = age-encryption.org/v1 ] || return 1
  bytes="$(wc -c < "$OUT" | tr -d '[:space:]')"
  jq -cn --arg archive "$(basename "$OUT")" --arg sha256 "$digest" --argjson bytes "$bytes" --arg verified_at "$(date -u +%FT%TZ)" '{stage:"ciphertext_verified",repositories:86,excluded:8,archive:$archive,sha256:$sha256,bytes:$bytes,verified_at:$verified_at,checksum_matches:true,restore_tested:false,offline_download_verified:false}' > "$STATUS.tmp"
  chmod 644 "$STATUS.tmp"; mv "$STATUS.tmp" "$STATUS"
}
if [ -e "$OUT" ]; then
  publish_verified || { echo "Existing archive verification failed; refusing overwrite."; exit 1; }
  exit 0
fi

# Export actual complete volume while the web server is not running. No plaintext tar on disk.
# Tar failure must not be masked by a successful encryption exit.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; rm -f "$OUT.partial"' EXIT
mkfifo "$TMP/archive.pipe"
tar -C /data --exclude='./cold-archives' -czf "$TMP/archive.pipe" . &
tar_pid=$!
if ! age -r "$FRIENDLY_COLD_EXPORT_RECIPIENT" -o "$OUT.partial" "$TMP/archive.pipe"; then kill "$tar_pid" 2>/dev/null || true; wait "$tar_pid" 2>/dev/null || true; exit 1; fi
wait "$tar_pid"
[ -s "$OUT.partial" ] || exit 1
mv "$OUT.partial" "$OUT"
sha256sum "$OUT" | sed 's@  /data/cold-archives/@  @' > "$OUT.sha256"
chmod 600 "$OUT" "$OUT.sha256"
echo "Encrypted offline archive created in /data/cold-archives."
