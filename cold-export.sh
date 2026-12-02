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
mkdir -p /data/cold-archives
chmod 700 /data/cold-archives
OUT="/data/cold-archives/friendly-git-$FRIENDLY_COLD_EXPORT_ID.tar.gz.age"
[ ! -e "$OUT" ] || { echo "Cold archive already exists; not overwriting."; exit 0; }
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
