#!/bin/sh
# One-time, resumable, non-destructive GitHub snapshot import. No source writes.
set -eu
umask 077
[ "${GITHUB_SNAPSHOT_ENABLED:-false}" = true ] || exit 0
[ -n "${GITHUB_SNAPSHOT_INVENTORY:-}" ] || exit 0
CONF=/data/gitea/conf/app.ini
STATE=/data/github-snapshot-2026-12-01
STATUS=/data/gitea/public/assets/github-snapshot-status.json
ORG=github-snapshot-2026-12-01
OWNER=customerservice-prog
ADMIN="${FRIENDLY_ADMIN_USER:-customerservice-prog}"
API=http://127.0.0.1:3000/api/v1
mkdir -p "$STATE/results" "$STATE/refs"
chmod 700 "$STATE" "$STATE/results" "$STATE/refs"
PENDING="$STATE/temporary-admin"
TMP="$(mktemp -d)"
printf '%s\n' "$GITHUB_SNAPSHOT_INVENTORY" > "$TMP/inventory.json"
jq -e --arg owner "$OWNER" '.version==1 and .owner==$owner and (.repos|type=="array") and (.repos|length>0) and ([.repos[].name]|unique|length)==(.repos|length) and all(.repos[]; (.id|tostring|test("^[0-9]+$")) and (.name|test("^[A-Za-z0-9_.-]+$")) and .name!="." and .name!=".." and (.visibility=="public" or .visibility=="private"))' "$TMP/inventory.json" >/dev/null
if [ -f "$STATE/inventory.json" ]; then
  cmp -s "$STATE/inventory.json" "$TMP/inventory.json" || { echo "Snapshot inventory changed; refusing to mix snapshots."; rm -rf "$TMP"; exit 1; }
else
  cp "$TMP/inventory.json" "$STATE/inventory.json"
fi
TOTAL="$(jq '.repos|length' "$STATE/inventory.json")"
run_git() { su-exec git:git env USER=git HOME=/data/git GITEA_CUSTOM=/data/gitea GITEA_WORK_DIR=/data/gitea gitea --config "$CONF" --work-path /data/gitea --custom-path /data/gitea "$@"; }
summarize() {
  phase="$1"
  count=0; empty=0; failed=0
  for f in "$STATE"/results/*.json; do
    [ -f "$f" ] || continue
    case "$(jq -r '.state' "$f")" in verified) count=$((count+1));; empty_verified) count=$((count+1)); empty=$((empty+1));; *) failed=$((failed+1));; esac
  done
  jq -cn --arg stage "$phase" --arg org "$ORG" --argjson total "$TOTAL" --argjson verified "$count" --argjson empty "$empty" --argjson failed "$failed" '{stage:$stage,organization:$org,inventory_date:"2026-12-01",total:$total,verified:$verified,empty_verified:$empty,needs_review:$failed,remaining:($total-$verified)}' > "$STATUS.tmp"
  chmod 644 "$STATUS.tmp"; mv "$STATUS.tmp" "$STATUS"
}
record() {
  jq -cn --arg name "$name" --arg id "$rid" --arg state "$1" --arg detail "$2" --arg time "$(date -u +%FT%TZ)" '{name:$name,source_id:$id,state:$state,detail:$detail,checked_at:$time}' > "$STATE/results/$rid.tmp"
  mv "$STATE/results/$rid.tmp" "$STATE/results/$rid.json"
}
cleanup() {
  [ -f "$PENDING" ] || return 0
  u="$(cat "$PENDING")"
  case "$u" in friendly-snap-[a-f0-9]*) ;; *) return 1;; esac
  users="$(run_git admin user list)" || return 1
  if printf '%s\n' "$users" | awk -v n="$u" '$2==n{found=1} END{exit !found}'; then
    run_git admin user delete --username "$u" >/dev/null || return 1
  fi
  rm -f "$PENDING"
}
finish() { rc=$?; unset TOKEN GITHUB_SNAPSHOT_TOKEN; if ! cleanup; then summarize temporary_identity_cleanup_failed; fi; rm -rf "$TMP"; exit "$rc"; }
trap finish EXIT
trap 'exit 1' INT TERM
cleanup || exit 1
if [ -s "$STATE/complete" ]; then summarize complete; exit 0; fi
summarize starting
for i in $(seq 1 60); do
  if curl -fsS --max-time 3 http://127.0.0.1:3000/api/healthz >/dev/null 2>&1; then break; fi
  sleep 2
done
BOT="friendly-snap-$(od -An -N10 -tx1 /dev/urandom | tr -d ' \n')"
PW="$(od -An -N28 -tx1 /dev/urandom | tr -d ' \n')Aa!9"
printf '%s\n' "$BOT" > "$PENDING"
run_git admin user create --username "$BOT" --email "$BOT@example.invalid" --password "$PW" --admin --must-change-password=false >/dev/null
unset PW
TOKEN="$(run_git admin user generate-access-token --username "$BOT" --token-name snapshot-import --scopes read:user,write:organization,write:repository,write:issue --raw | tail -n 1)"
[ -n "$TOKEN" ]
# Never send the local admin token to GitHub; all local API calls use loopback.
request() {
  method="$1"; url="$2"; shift 2
  curl -sS --max-time 1200 -o "$TMP/reply.json" -w '%{http_code}' -H "Authorization: token $TOKEN" -H "Sudo: $ADMIN" -H "Content-Type: application/json" -X "$method" "$url" "$@"
}
code="$(request GET "$API/user")"
[ "$code" = 200 ] && jq -e --arg user "$ADMIN" '(.login|ascii_downcase)==($user|ascii_downcase)' "$TMP/reply.json" >/dev/null || { summarize identity_failed; exit 1; }
code="$(request GET "$API/orgs/$ORG")"
if [ "$code" = 404 ]; then
  [ ! -f "$STATE/org-id" ] || { summarize organization_missing; exit 1; }
  jq -cn --arg name "$ORG" '{username:$name,full_name:"GitHub Snapshot - December 1, 2026",visibility:"private",description:"Independent point-in-time repository copies. Original GitHub repositories are untouched."}' > "$TMP/org.json"
  code="$(request POST "$API/orgs" --data-binary @"$TMP/org.json")"
  [ "$code" = 201 ] || { summarize "organization_create_http_$code"; exit 1; }
  jq -er '.id' "$TMP/reply.json" > "$STATE/org-id"
elif [ "$code" = 200 ]; then
  [ -f "$STATE/org-id" ] && [ "$(jq -er '.id' "$TMP/reply.json")" = "$(cat "$STATE/org-id")" ] || { summarize organization_collision; exit 1; }
else summarize "organization_lookup_http_$code"; exit 1; fi
jq -e '.visibility=="private"' "$TMP/reply.json" >/dev/null || { summarize organization_not_private; exit 1; }
# No PAT is written to disk. Private imports wait until the owner supplies one.
cat > "$TMP/askpass" <<'ASK'
#!/bin/sh
case "$1" in *Username*) printf '%s\n' 'x-access-token';; *) printf '%s\n' "${GITHUB_SNAPSHOT_TOKEN:-}";; esac
ASK
chmod 700 "$TMP/askpass"
export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="$TMP/askpass" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
# An unauthenticated full GitHub metadata migration may hit the API rate limit.
# Bound the anonymous pass; all remaining repositories wait for a read-only credential.
anon_attempts=0
jq -c '.repos | sort_by((.visibility!="public"),.size_kib)[]' "$STATE/inventory.json" > "$TMP/queue"
while IFS= read -r item; do
  name="$(printf '%s' "$item" | jq -r '.name')"
  rid="$(printf '%s' "$item" | jq -r '.id')"
  vis="$(printf '%s' "$item" | jq -r '.visibility')"
  branch="$(printf '%s' "$item" | jq -r '.default_branch // "main"')"
  if [ -f "$STATE/results/$rid.json" ] && jq -e '.state=="verified" or .state=="empty_verified"' "$STATE/results/$rid.json" >/dev/null; then continue; fi
  if [ -z "${GITHUB_SNAPSHOT_TOKEN:-}" ]; then
    [ "$vis" = public ] || continue
    [ "$anon_attempts" -lt 4 ] || break
    anon_attempts=$((anon_attempts+1))
  fi
  summarize importing
  url="https://github.com/$OWNER/$name.git"
  # Use Git transport for an independently captured branch/tag manifest.
  if ! git -c credential.helper= -c http.followRedirects=false ls-remote --refs --heads --tags "$url" > "$TMP/upstream" 2>/dev/null; then record source_access_failed "Git read unavailable"; continue; fi
  LC_ALL=C sort "$TMP/upstream" > "$TMP/expected"
  code="$(request GET "$API/repos/$ORG/$name")"
  if [ "$code" != 404 ]; then
    # An existing repository may be incomplete or edited. Never replace it.
    record existing_needs_review "Destination exists; manual verification required"; continue
  fi
  if [ ! -s "$TMP/expected" ]; then
    jq -cn --arg name "$name" --arg branch "$branch" '{name:$name,private:true,auto_init:false,default_branch:$branch}' > "$TMP/body.json"
    code="$(request POST "$API/orgs/$ORG/repos" --data-binary @"$TMP/body.json")" || { record create_failed "Transport error"; continue; }
    [ "$code" = 201 ] || { record create_failed "HTTP $code"; continue; }
    jq -e '.private==true and .empty==true' "$TMP/reply.json" >/dev/null || { record verification_failed "Expected private empty repo"; continue; }
    cp "$TMP/expected" "$STATE/refs/$rid.tsv"
    record empty_verified "No source branch/tag refs; empty repo retained"
    continue
  fi
  # Token is read from the environment by jq, rather than put into shell command arguments.
  jq -cn --arg url "$url" --arg name "$name" --arg org "$ORG" '{clone_addr:$url,repo_name:$name,repo_owner:$org,service:"github",private:true,mirror:false,lfs:true,wiki:true,milestones:true,labels:true,issues:true,pull_requests:true,releases:true,auth_token:(env.GITHUB_SNAPSHOT_TOKEN // "")}' > "$TMP/body.json"
  if ! code="$(request POST "$API/repos/migrate" --data-binary @"$TMP/body.json")"; then record migration_unconfirmed "Transport timeout; check destination"; rm -f "$TMP/body.json"; continue; fi
  rm -f "$TMP/body.json"
  if [ "$code" != 201 ]; then record migration_failed "HTTP $code"; if [ -z "${GITHUB_SNAPSHOT_TOKEN:-}" ]; then break; fi; continue; fi
  jq -e '.private==true and .mirror==false and .empty==false' "$TMP/reply.json" >/dev/null || { record verification_failed "Repository privacy/state mismatch"; continue; }
  path="/data/git/repositories/$ORG/$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]').git"
  if ! su-exec git:git git --git-dir="$path" for-each-ref --format='%(objectname)%09%(refname)' refs/heads refs/tags > "$TMP/local"; then record verification_failed "Git ref read failed"; continue; fi
  LC_ALL=C sort "$TMP/local" > "$TMP/actual"
  if ! cmp -s "$TMP/expected" "$TMP/actual"; then record verification_failed "Source refs changed or destination refs differ"; continue; fi
  if ! su-exec git:git git --git-dir="$path" fsck --connectivity-only --no-dangling >/dev/null 2>&1; then record verification_failed "Git connectivity check failed"; continue; fi
  cp "$TMP/expected" "$STATE/refs/$rid.tsv"
  record verified "Native metadata/LFS migration returned success; branch/tag hashes and object connectivity verified"
done < "$TMP/queue"
summarize awaiting_review
verified="$(jq -r '.verified' "$STATUS")"
if [ "$verified" = "$TOTAL" ]; then
  printf '%s\n' "$(date -u +%FT%TZ)" > "$STATE/complete"
  summarize complete
elif [ -z "${GITHUB_SNAPSHOT_TOKEN:-}" ]; then summarize awaiting_read_only_github_token
else summarize incomplete_review_required
fi
