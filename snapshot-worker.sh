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
# Preserve the original inventory for the audit, and record explicit owner exclusions separately.
if [ -n "${GITHUB_SNAPSHOT_EXCLUSIONS:-}" ]; then
  printf '%s\n' "$GITHUB_SNAPSHOT_EXCLUSIONS" > "$TMP/exclusions-input"
  jq -e --slurpfile original "$STATE/inventory.json" '
    type=="array" and length>0 and ([.[].id]|unique|length)==length and
    all(.[]; . as $e | any($original[0].repos[]; (.id|tostring)==($e.id|tostring) and .name==$e.name and .size_kib==0))
  ' "$TMP/exclusions-input" >/dev/null
  jq -Sc 'sort_by(.id)' "$TMP/exclusions-input" > "$TMP/exclusions.json"
  if [ -f "$STATE/exclusions.json" ]; then
    cmp -s "$STATE/exclusions.json" "$TMP/exclusions.json" || { echo "Exclusion set changed; review required."; exit 1; }
  else
    cp "$TMP/exclusions.json" "$STATE/exclusions.json"
  fi
elif [ -f "$STATE/exclusions.json" ]; then
  cp "$STATE/exclusions.json" "$TMP/exclusions.json"
else
  printf '[]\n' > "$TMP/exclusions.json"
fi
jq --slurpfile ex "$TMP/exclusions.json" '.repos |= map(select((.id|tostring) as $id | (any($ex[0][]; (.id|tostring)==$id)|not)))' "$STATE/inventory.json" > "$TMP/active-inventory.json"
jq -r '.repos[].id' "$TMP/active-inventory.json" > "$TMP/active-ids"
TOTAL="$(jq '.repos|length' "$TMP/active-inventory.json")"
EXCLUDED="$(jq length "$TMP/exclusions.json")"

run_git() { su-exec git:git env USER=git HOME=/data/git GITEA_CUSTOM=/data/gitea GITEA_WORK_DIR=/data/gitea gitea --config "$CONF" --work-path /data/gitea --custom-path /data/gitea "$@"; }
summarize() {
  phase="$1"
  count=0; empty=0; failed=0
  while IFS= read -r active_id; do
    f="$STATE/results/$active_id.json"
    [ -f "$f" ] || continue
    case "$(jq -r '.state' "$f")" in verified) count=$((count+1));; empty_verified) count=$((count+1)); empty=$((empty+1));; *) failed=$((failed+1));; esac
  done < "$TMP/active-ids"
  # Emit only aggregate failure categories, no names, tokens, or upstream error text.
  jq -s --slurpfile inv "$TMP/active-inventory.json" '[.[] | select(.source_id as $id | any($inv[0].repos[]; (.id|tostring)==($id|tostring))) | select(.state!="verified" and .state!="empty_verified")] | group_by(.state) | map({state:.[0].state,count:length})' "$STATE"/results/*.json > "$TMP/failure-categories.json" 2>/dev/null || printf '[]\n' > "$TMP/failure-categories.json"
  jq -cn --slurpfile failures "$TMP/failure-categories.json" --arg stage "$phase" --arg org "$ORG" --argjson total "$TOTAL" --argjson excluded "$EXCLUDED" --argjson verified "$count" --argjson empty "$empty" --argjson failed "$failed" '{stage:$stage,organization:$org,inventory_date:"2026-12-01",total:$total,excluded:$excluded,verified:$verified,empty_verified:$empty,needs_review:$failed,remaining:($total-$verified),failure_categories:$failures[0]}' > "$STATUS.tmp"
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
if [ -s "$STATE/complete" ] && { [ "$EXCLUDED" = 0 ] || { [ -s "$STATE/exclusions-applied.json" ] && cmp -s "$STATE/exclusions-applied.json" "$TMP/exclusions.json"; }; }; then summarize complete; exit 0; fi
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
# Delete only the explicitly requested empty repositories on this Friendly Git server.
# Never use GitHub's credential for deletions. Check both local namespaces and read back absence.
if [ "$EXCLUDED" -gt 0 ] && { [ ! -s "$STATE/exclusions-applied.json" ] || ! cmp -s "$STATE/exclusions-applied.json" "$TMP/exclusions.json"; }; then
  summarize cleaning_requested_empty_repositories
  mkdir -p "$STATE/cleanup"
  chmod 700 "$STATE/cleanup"
  deleted=0; absent=0; blocked=0
  jq -c '.[]' "$TMP/exclusions.json" > "$TMP/cleanup-queue"
  while IFS= read -r target; do
    name="$(printf '%s' "$target" | jq -r .name)"
    rid="$(printf '%s' "$target" | jq -r .id)"
    for namespace in "$ORG" "$ADMIN"; do
      endpoint="$API/repos/$namespace/$name"
      outcome=blocked
      code="$(request GET "$endpoint")" || code=000
      if [ "$code" = 404 ]; then
        outcome=already_absent
        absent=$((absent+1))
      elif [ "$code" = 200 ] && jq -e --arg owner "$namespace" --arg name "$name" '.empty==true and (.name|ascii_downcase)==($name|ascii_downcase) and (.owner.login|ascii_downcase)==($owner|ascii_downcase)' "$TMP/reply.json" >/dev/null; then
        lower="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
        local_owner="$(printf '%s' "$namespace" | tr '[:upper:]' '[:lower:]')"
        repo_dir="/data/git/repositories/$local_owner/$lower.git"
        wiki_dir="/data/git/repositories/$local_owner/$lower.wiki.git"
        safe=true
        for dir in "$repo_dir" "$wiki_dir"; do
          if [ -d "$dir" ]; then
            if ! su-exec git:git git --git-dir="$dir" for-each-ref --format='%(refname)' > "$TMP/cleanup-refs"; then safe=false
            elif [ -s "$TMP/cleanup-refs" ]; then safe=false; fi
          fi
        done
        if [ "$safe" = true ]; then
          code="$(request DELETE "$endpoint")" || code=000
          if [ "$code" = 204 ]; then
            code="$(request GET "$endpoint")" || code=000
            if [ "$code" = 404 ]; then outcome=deleted; deleted=$((deleted+1)); fi
          fi
        fi
      fi
      if [ "$outcome" = blocked ]; then blocked=$((blocked+1)); fi
      jq -cn --arg name "$name" --arg owner "$namespace" --arg result "$outcome" '{name:$name,owner:$owner,result:$result}' > "$STATE/cleanup/$rid-$namespace.json"
    done
  done < "$TMP/cleanup-queue"
  CLEAN_STATUS=/data/gitea/public/assets/github-snapshot-cleanup-status.json
  phase=verified
  if [ "$blocked" -gt 0 ]; then phase=needs_review; fi
  jq -cn --arg stage "$phase" --argjson requested "$EXCLUDED" --argjson deleted "$deleted" --argjson absent "$absent" --argjson blocked "$blocked" '{stage:$stage,requested_repositories:$requested,local_locations_checked:($requested*2),deleted:$deleted,already_absent:$absent,blocked:$blocked}' > "$CLEAN_STATUS.tmp"
  chmod 644 "$CLEAN_STATUS.tmp"; mv "$CLEAN_STATUS.tmp" "$CLEAN_STATUS"
  [ "$blocked" = 0 ] || { summarize cleanup_needs_review; exit 1; }
  cp "$TMP/exclusions.json" "$STATE/exclusions-applied.json"
  rm -f "$STATE/complete"
fi
if [ "${GITHUB_SNAPSHOT_CLEANUP_ONLY:-false}" = true ]; then
  summarize incomplete_review_required
  exit 0
fi

# Use a temporary protected header and Git config, never commit or print credentials.
# The files live in the private temporary directory and the exit trap removes them.
cat > "$TMP/askpass" <<'ASK'
#!/bin/sh
case "$1" in *Username*) printf '%s\n' 'customerservice-prog';; *) printf '%s\n' "${GITHUB_SNAPSHOT_TOKEN:-}";; esac
ASK
chmod 700 "$TMP/askpass"
export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="$TMP/askpass" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
DIAG=/data/gitea/public/assets/github-snapshot-auth-status.json
probe_stage=no_token
api_identity=000; api_repository=000; api_contents=000; git_read=false
publish_probe() {
  jq -cn --arg stage "$probe_stage" --arg identity "$api_identity" --arg repository "$api_repository" --arg contents "$api_contents" --argjson git_read "$git_read" '{stage:$stage,github_identity_http:$identity,private_repository_http:$repository,private_contents_http:$contents,private_git_read:$git_read}' > "$DIAG.tmp"
  chmod 644 "$DIAG.tmp"; mv "$DIAG.tmp" "$DIAG"
}
if [ -n "${GITHUB_SNAPSHOT_TOKEN:-}" ]; then
  # Handle accidental clipboard whitespace, without changing the actual token characters.
  GITHUB_SNAPSHOT_TOKEN="$(printf '%s' "$GITHUB_SNAPSHOT_TOKEN" | tr -d '\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  export GITHUB_SNAPSHOT_TOKEN
  case "$GITHUB_SNAPSHOT_TOKEN" in
    ''|*[!a-zA-Z0-9_]*) probe_stage=invalid_token_format; publish_probe; summarize authorization_required; exit 0;;
  esac
  printf 'Authorization: Bearer %s\n' "$GITHUB_SNAPSHOT_TOKEN" > "$TMP/github-auth"
  github_get() {
    curl -sS --max-time 25 --header @"$TMP/github-auth" -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' -o "$TMP/github-response" -w '%{http_code}' "https://api.github.com/$1"
  }
  # Choose one known nonempty private repo, rather than retrying all private repos on a bad credential.
  sample="$(jq -r '[.repos[]|select(.visibility=="private" and .size_kib>0)]|sort_by(.size_kib)|.[0].name // empty' "$TMP/active-inventory.json")"
  if [ -n "$sample" ]; then
    api_identity="$(github_get user)" || api_identity=000
    identity_ok=false
    if [ "$api_identity" = 200 ] && jq -e --arg owner "$OWNER" '(.login|ascii_downcase)==($owner|ascii_downcase)' "$TMP/github-response" >/dev/null; then identity_ok=true; fi
    if [ "$identity_ok" != true ]; then probe_stage=identity_not_authorized; publish_probe; summarize authorization_required; exit 0; fi
    api_repository="$(github_get "repos/$OWNER/$sample")" || api_repository=000
    if [ "$api_repository" != 200 ]; then probe_stage=private_repository_access_denied; publish_probe; summarize authorization_required; exit 0; fi
    api_contents="$(github_get "repos/$OWNER/$sample/contents")" || api_contents=000
    if [ "$api_contents" != 200 ]; then probe_stage=private_contents_access_denied; publish_probe; summarize authorization_required; exit 0; fi
    # Basic auth uses the actual account name for personal access tokens. Header is host-scoped.
    basic="$(printf '%s:%s' "$OWNER" "$GITHUB_SNAPSHOT_TOKEN" | base64 | tr -d '\n')"
    printf '[http "https://github.com/"]\n\textraHeader = Authorization: Basic %s\n' "$basic" > "$TMP/git-auth.conf"
    unset basic
    export GIT_CONFIG_GLOBAL="$TMP/git-auth.conf"
    if git -c credential.helper= -c http.version=HTTP/1.1 -c http.followRedirects=false ls-remote --refs --heads --tags "https://github.com/$OWNER/$sample.git" > "$TMP/probe-refs" 2>/dev/null; then
      git_read=true; probe_stage=authorized
    else
      probe_stage=git_transport_failed; publish_probe; summarize authorization_required; exit 0
    fi
  else
    probe_stage=no_private_repositories
  fi
  rm -f "$TMP/github-response" "$TMP/github-auth" "$TMP/probe-refs"
fi
publish_probe
# An unauthenticated full GitHub metadata migration may hit the API rate limit.
# Bound the anonymous pass; all remaining repositories wait for a read-only credential.
anon_attempts=0
jq -c '.repos | sort_by((.visibility!="public"),.size_kib)[]' "$TMP/active-inventory.json" > "$TMP/queue"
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
  if ! git -c credential.helper= -c http.version=HTTP/1.1 -c http.followRedirects=false ls-remote --refs --heads --tags "$url" > "$TMP/upstream" 2>/dev/null; then record source_access_failed "Git read unavailable"; continue; fi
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
