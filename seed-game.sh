#!/bin/sh
set -eu
umask 077
export GITEA_CUSTOM=/data/gitea GITEA_WORK_DIR=/data/gitea HOME=/data/git
CONF=/data/gitea/conf/app.ini
ADMIN="${FRIENDLY_ADMIN_USER:-customerservice-prog}"
case "$ADMIN" in *[!a-zA-Z0-9_.-]*|'') exit 1 ;; esac
API=http://127.0.0.1:3000/api/v1
ROOT=/opt/friendly/maze-munch
STATUS=/data/gitea/public/assets/maze-munch/v2-status.json
RELEASE_MARKER=/data/gitea/conf/.maze-munch-v2-merged
EXPECTED_BASE=86df1a3e972d4bcf3868fc2fc92edfec644ace31
READY=/data/gitea/public/assets/friendly_game_ready
STATE=/data/gitea/conf/.friendly-maze-munch-id
PENDING=/data/gitea/conf/.friendly-maze-munch-seed-user
DESC="Maze Munch - original neon maze-chase arcade game (Friendly Git test)"
NAME=maze-munch
BRANCH=feature-tent-takeover-v2
EP="$API/repos/$ADMIN/$NAME"
run_git() { su-exec git:git env USER=git HOME=/data/git gitea --config "$CONF" --work-path /data/gitea --custom-path /data/gitea "$@"; }
status() { printf '{"stage":"%s"}\n' "$1" > "$STATUS.tmp"; chmod 644 "$STATUS.tmp"; mv "$STATUS.tmp" "$STATUS"; echo "Maze Munch: $1"; }
cleanup() {
  [ -f "$PENDING" ] || return 0
  B="$(cat "$PENDING")"
  case "$B" in friendly-maze-seed-[a-f0-9]*) ;; *) return 1;; esac
  users="$(run_git admin user list)" || return 1
  if printf '%s\n' "$users" | awk -v n="$B" '$2==n{found=1} END{exit !found}'; then
    run_git admin user delete --username "$B" >/dev/null || return 1
  fi
  rm -f "$PENDING"
}
cleanup || exit 1
if [ -s "$RELEASE_MARKER" ]; then
  sha="$(cat "$RELEASE_MARKER")"
  case "$sha" in *[!a-f0-9]*|'') exit 1;; esac
  printf '{"stage":"verified","version":"2.0.0","commit":"%s"}\n' "$sha" > "$STATUS.tmp"
  chmod 644 "$STATUS.tmp"; mv "$STATUS.tmp" "$STATUS"
  exit 0
fi
rm -f "$READY"
status waiting_for_service
for i in $(seq 1 45); do
  if curl -fsS --max-time 3 http://127.0.0.1:3000/api/healthz >/dev/null 2>&1; then break; fi
  sleep 2
done
TMP="$(mktemp -d)"
finish() { code=$?; rm -rf "$TMP"; if ! cleanup; then status temporary_identity_cleanup_failed; exit 1; fi; if [ "$code" -ne 0 ]; then echo "Maze Munch provisioning stopped safely."; if [ -f "$STATUS" ] && jq -e '.stage=="waiting_for_service"' "$STATUS" >/dev/null 2>&1; then status credential_or_startup_failed; fi; fi; exit "$code"; }
trap finish EXIT
trap 'exit 1' INT TERM
BOT="friendly-maze-seed-$(od -An -N10 -tx1 /dev/urandom | tr -d ' \n')"
PW="$(od -An -N28 -tx1 /dev/urandom | tr -d ' \n')Aa!9"
printf '%s\n' "$BOT" > "$PENDING"
run_git admin user create --username "$BOT" --email "$BOT@example.invalid" --password "$PW" --admin --must-change-password=false >/dev/null
unset PW
TOKEN="$(run_git admin user generate-access-token --username "$BOT" --token-name maze-munch-provision --scopes read:user,write:repository,write:issue --raw | tail -n 1)"
[ -n "$TOKEN" ]
request() {
  method="$1"; url="$2"; shift 2
  curl -sS --max-time 25 -o "$TMP/response.json" -w '%{http_code}' -H "Authorization: token $TOKEN" -H "Sudo: $ADMIN" -H "Content-Type: application/json" -X "$method" "$url" "$@"
}
need() { if [ "$1" != "$2" ]; then echo "Unexpected HTTP $1 (expected $2)"; status "$3-http-$1"; exit 1; fi; }
status checking_owner_identity
code="$(request GET "$API/user")"; need "$code" 200 identity_failed
jq -e --arg owner "$ADMIN" '(.login|ascii_downcase)==($owner|ascii_downcase)' "$TMP/response.json" >/dev/null
code="$(request GET "$EP")"
if [ "$code" != 200 ]; then status existing_repository_required; exit 1; fi
[ -f "$STATE" ] && [ "$(jq -er '.id' "$TMP/response.json")" = "$(cat "$STATE")" ] || { status repository_identity_mismatch; exit 1; }
jq -e --arg owner "$ADMIN" --arg desc "$DESC" '.private == true and .description == $desc and (.owner.login|ascii_downcase)==($owner|ascii_downcase)' "$TMP/response.json" >/dev/null
status repository_created
repo_dir="/data/git/repositories/$(printf '%s' "$ADMIN" | tr '[:upper:]' '[:lower:]')/$NAME.git"
repo_git() { su-exec git:git git --git-dir="$repo_dir" "$@"; }
# A successful earlier run can be checked again without changing any user files.
all_match() {
  ref="$1"
  (cd "$ROOT"; find . -type f | sort) > "$TMP/paths"
  while IFS= read -r f; do
    f="${f#./}"
    repo_git show "$ref:$f" > "$TMP/compare" 2>/dev/null || return 1
    cmp -s "$ROOT/$f" "$TMP/compare" || return 1
  done < "$TMP/paths"
}
if ! all_match refs/heads/main; then
  [ "$(repo_git rev-parse refs/heads/main)" = "$EXPECTED_BASE" ] || { status main_changed_no_overwrite; exit 1; }
  if ! repo_git show-ref --verify --quiet "refs/heads/$BRANCH"; then
    jq -cn --arg b "$BRANCH" '{new_branch_name:$b,old_ref_name:"main"}' > "$TMP/branch.json"
    code="$(request POST "$EP/branches" --data-binary @"$TMP/branch.json")"; need "$code" 201 branch_create_failed
  fi
  if ! all_match "refs/heads/$BRANCH"; then
    # Preserve concurrent edits: only update an untouched feature branch based on verified v1.
    [ "$(repo_git rev-parse "refs/heads/$BRANCH")" = "$EXPECTED_BASE" ] || { status feature_branch_changed_no_overwrite; exit 1; }
    (cd "$ROOT"; find . -type f | sort) > "$TMP/paths"
    : > "$TMP/ops"
    while IFS= read -r f; do
      f="${f#./}"
      if repo_git cat-file -e "refs/heads/$BRANCH:$f" 2>/dev/null; then
        sha="$(repo_git rev-parse "refs/heads/$BRANCH:$f")"
        base_sha="$(repo_git rev-parse "refs/heads/main:$f")"
        [ "$sha" = "$base_sha" ] || { status branch_readme_changed; exit 1; }
        jq -cn --arg path "$f" --arg sha "$sha" --rawfile body "$ROOT/$f" '{operation:"update",path:$path,sha:$sha,content:($body|@base64)}' >> "$TMP/ops"
      else
        jq -cn --arg path "$f" --rawfile body "$ROOT/$f" '{operation:"create",path:$path,content:($body|@base64)}' >> "$TMP/ops"
      fi
    done < "$TMP/paths"
    jq -sc --arg branch "$BRANCH" '{branch:$branch,message:"Tent Takeover v2: original tent and sledgehammer art, three mazes, dash and shield",files:.}' "$TMP/ops" > "$TMP/commit.json"
    code="$(request POST "$EP/contents" --data-binary @"$TMP/commit.json")"; need "$code" 201 feature_commit_failed
  fi
  all_match "refs/heads/$BRANCH" || { status feature_content_verification_failed; exit 1; }
  status branch_and_commit_verified
  code="$(request GET "$EP/pulls?state=all&limit=50")"; need "$code" 200 pull_request_lookup_failed
  PR="$(jq -r --arg b "$BRANCH" '[.[] | select(.head.ref==$b and .base.ref=="main")]|first|.number // empty' "$TMP/response.json")"
  if [ -z "$PR" ]; then
    jq -cn --arg b "$BRANCH" '{head:$b,base:"main",title:"Tent Takeover v2.0",body:"Original tent and animated sledgehammer art, three layouts, dash, shield, supply crates and twelve gameplay tests. Build-time tests passed."}' > "$TMP/pr.json"
    code="$(request POST "$EP/pulls" --data-binary @"$TMP/pr.json")"; need "$code" 201 pull_request_create_failed
    PR="$(jq -er '.number' "$TMP/response.json")"
  fi
  case "$PR" in *[!0-9]*|'') exit 1;; esac
  status pull_request_created
  [ "$(repo_git rev-parse refs/heads/main)" = "$EXPECTED_BASE" ] || { status main_changed_before_merge; exit 1; }
  jq -cn --arg head "$(repo_git rev-parse "refs/heads/$BRANCH")" '{do:"merge",head_commit_id:$head,merge_title_field:"Merge Tent Takeover v2.0",delete_branch_after_merge:false}' > "$TMP/merge.json"
  for i in $(seq 1 12); do
    code="$(request GET "$EP/pulls/$PR")"; need "$code" 200 pull_request_read_failed
    if jq -e '.merged == true' "$TMP/response.json" >/dev/null; then break; fi
    if ! jq -e '.state == "open"' "$TMP/response.json" >/dev/null; then status pull_request_closed_unmerged; exit 1; fi
    code="$(request POST "$EP/pulls/$PR/merge" --data-binary @"$TMP/merge.json")"
    case "$code" in 200|204) break ;; 405|409) sleep 3 ;; *) status merge_failed; exit 1;; esac
  done
  code="$(request GET "$EP/pulls/$PR")"; need "$code" 200 pull_request_read_failed
  jq -e '.merged == true' "$TMP/response.json" >/dev/null || { status merge_unverified; exit 1; }
fi
all_match refs/heads/main || { status main_content_verification_failed; exit 1; }
code="$(request GET "$EP/pulls?state=closed&limit=50")"; need "$code" 200 merge_readback_failed
jq -e --arg b "$BRANCH" 'any(.[]; .head.ref==$b and .base.ref=="main" and .merged==true)' "$TMP/response.json" >/dev/null || { status merge_readback_failed; exit 1; }
code="$(request GET "$EP")"; need "$code" 200 repo_readback_failed
jq -e '.private==true and .empty==false and .default_branch=="main"' "$TMP/response.json" >/dev/null
unset TOKEN
cleanup || { status temporary_identity_cleanup_failed; exit 1; }
sha="$(repo_git rev-parse refs/heads/main)"
printf '%s\n' "$sha" > "$RELEASE_MARKER.tmp"; mv "$RELEASE_MARKER.tmp" "$RELEASE_MARKER"
printf '{"stage":"verified","version":"2.0.0","commit":"%s"}\n' "$sha" > "$STATUS.tmp"
chmod 644 "$STATUS.tmp"; mv "$STATUS.tmp" "$STATUS"
printf 'ready\n' > "$READY"; chmod 644 "$READY"
echo "Tent Takeover v2 merged and content verified: $sha"
