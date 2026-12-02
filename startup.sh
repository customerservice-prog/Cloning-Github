#!/bin/sh
set -eu
umask 027
export GITEA_WORK_DIR=/data/gitea
export GITEA_CUSTOM=/data/gitea
export HOME=/data/git
mkdir -p /data/git/repositories /data/gitea/conf /data/gitea/public/assets/css /data/gitea/public/assets/img /data/gitea/log
cp /opt/friendly/theme-friendly.css /data/gitea/public/assets/css/theme-friendly.css
cp /opt/friendly/logo.svg /data/gitea/public/assets/img/logo.svg
cp /opt/friendly/logo.svg /data/gitea/public/assets/img/favicon.svg
mkdir -p /data/gitea/templates/custom /data/gitea/templates/user/dashboard /data/gitea/templates/user/auth /data/gitea/public/assets/js
cp /opt/friendly/dashboard.tmpl /data/gitea/templates/user/dashboard/dashboard.tmpl
cp /opt/friendly/signin.tmpl /data/gitea/templates/user/auth/signin.tmpl
cp /opt/friendly/home.tmpl /data/gitea/templates/home.tmpl
mkdir -p /data/gitea/templates/base /data/gitea/templates/repo /data/gitea/public/assets/preview
cp /opt/friendly/preview/index.html /data/gitea/public/assets/preview/index.html
cp /opt/friendly/preview/demo.js /data/gitea/public/assets/preview/demo.js
cp /opt/friendly/preview/demo.css /data/gitea/public/assets/preview/demo.css
mkdir -p /data/gitea/public/assets/maze-munch
cp /opt/friendly/maze-munch/index.html /opt/friendly/maze-munch/style.css /opt/friendly/maze-munch/core.js /opt/friendly/maze-munch/game.js /data/gitea/public/assets/maze-munch/
rm -f /data/gitea/public/assets/friendly_game_ready
cp /opt/friendly/footer-content.tmpl /data/gitea/templates/base/footer_content.tmpl
cp /opt/friendly/native-footer.tmpl /data/gitea/templates/base/footer.tmpl
cp /opt/friendly/native-navbar.tmpl /data/gitea/templates/base/head_navbar.tmpl
cp /opt/friendly/repo-header.tmpl /data/gitea/templates/repo/header.tmpl
cp /opt/friendly/repo-home.tmpl /data/gitea/templates/repo/home.tmpl
cp /opt/friendly/repo-view-content.tmpl /data/gitea/templates/repo/view_content.tmpl
cp /opt/friendly/repo-view-list.tmpl /data/gitea/templates/repo/view_list.tmpl
cp /opt/friendly/repo-sidebar-top.tmpl /data/gitea/templates/repo/home_sidebar_top.tmpl
cp /opt/friendly/repo-sidebar-bottom.tmpl /data/gitea/templates/repo/home_sidebar_bottom.tmpl
cp /opt/friendly/header.tmpl /data/gitea/templates/custom/header.tmpl
cp /opt/friendly/friendly-layout.css /data/gitea/public/assets/css/friendly-layout.css
cp /opt/friendly/friendly-layout.js /data/gitea/public/assets/js/friendly-layout.js
chown -R git:git /data/gitea/templates /data/gitea/public
CONF=/data/gitea/conf/app.ini
LANDING="${FRIENDLY_LANDING_PAGE:-home}"
case "$LANDING" in home|login) ;; *) LANDING=home ;; esac
URL="${FRIENDLY_ROOT_URL:-https://${RAILWAY_PUBLIC_DOMAIN:?Public domain required}/}"
DOMAIN="$(printf '%s' "$URL" | sed 's#^https://##;s#/$##')"
if [ ! -f "$CONF" ]; then
  SECRET_KEY="$(gitea generate secret SECRET_KEY)"
  INTERNAL_TOKEN="$(gitea generate secret INTERNAL_TOKEN)"
  LFS_SECRET="$(gitea generate secret LFS_JWT_SECRET)"
  cat > "$CONF" <<EOF
APP_NAME = Friendly Git
RUN_USER = git
RUN_MODE = prod
WORK_PATH = /data/gitea

[database]
DB_TYPE = sqlite3
PATH = /data/gitea/gitea.db
SQLITE_JOURNAL_MODE = WAL

[repository]
ROOT = /data/git/repositories
DEFAULT_PRIVATE = private
FORCE_PRIVATE = true
DEFAULT_BRANCH = main
ENABLE_PUSH_CREATE_USER = true
DEFAULT_PUSH_CREATE_PRIVATE = true

[server]
APP_DATA_PATH = /data/gitea
DOMAIN = $DOMAIN
ROOT_URL = $URL
HTTP_ADDR = 0.0.0.0
HTTP_PORT = 3000
DISABLE_SSH = true
LFS_START_SERVER = true
LFS_JWT_SECRET = $LFS_SECRET
OFFLINE_MODE = true
LANDING_PAGE = $LANDING

[security]
INSTALL_LOCK = true
SECRET_KEY = $SECRET_KEY
INTERNAL_TOKEN = $INTERNAL_TOKEN
REVERSE_PROXY_LIMIT = 1
MIN_PASSWORD_LENGTH = 12
DISABLE_GIT_HOOKS = true
DISABLE_QUERY_AUTH_TOKEN = true

[service]
DISABLE_REGISTRATION = true
REQUIRE_SIGNIN_VIEW = true
DEFAULT_USER_VISIBILITY = private
DEFAULT_ORG_VISIBILITY = private
ENABLE_PASSWORD_SIGNIN_FORM = true

[session]
PROVIDER = db
COOKIE_SECURE = true
COOKIE_NAME = friendly_git_session

[ui]
DEFAULT_THEME = friendly
THEMES = friendly,gitea-dark,gitea-auto,gitea-light

[actions]
ENABLED = true
LOG_RETENTION_DAYS = 30
ARTIFACT_RETENTION_DAYS = 14

[oauth2_client]
ENABLE_AUTO_REGISTRATION = false
ACCOUNT_LINKING = login

[log]
MODE = console
LEVEL = Info
EOF
fi
# Update persisted settings as well as new installs, preserving all other data.
if ! grep -Eq '^[[:space:]]*LANDING_PAGE[[:space:]]*=' "$CONF"; then
  sed -i "/^\\[server\\][[:space:]]*$/a LANDING_PAGE = $LANDING" "$CONF"
else
  sed -i "s/^[[:space:]]*LANDING_PAGE[[:space:]]*=.*/LANDING_PAGE = $LANDING/" "$CONF"
fi
chown git:git /data /data/git /data/git/repositories /data/gitea /data/gitea/conf /data/gitea/public /data/gitea/public/assets /data/gitea/public/assets/css /data/gitea/public/assets/img /data/gitea/log "$CONF" /data/gitea/public/assets/css/theme-friendly.css /data/gitea/public/assets/img/logo.svg /data/gitea/public/assets/img/favicon.svg
chmod 600 "$CONF"
# Override persisted settings on every deployment without replacing the database or secrets.
export GITEA__actions__ENABLED=true GITEA__actions__LOG_RETENTION_DAYS=30 GITEA__actions__ARTIFACT_RETENTION_DAYS=14
export GITEA__packages__ENABLED=true GITEA__oauth2_client__ENABLE_AUTO_REGISTRATION=false GITEA__oauth2_client__ACCOUNT_LINKING=login
export GITEA__security__MIN_PASSWORD_LENGTH=12 GITEA__security__DISABLE_GIT_HOOKS=true GITEA__security__DISABLE_QUERY_AUTH_TOKEN=true
export GITEA__service__DISABLE_REGISTRATION=true GITEA__service__REQUIRE_SIGNIN_VIEW=true
export GITEA__server__LANDING_PAGE="$LANDING"
export GITEA__repository__FORCE_PRIVATE=true GITEA__repository__DEFAULT_PRIVATE=private
# Gitea reads env-to-ini via its official startup helper; we use its CLI explicitly.
if command -v environment-to-ini >/dev/null 2>&1; then environment-to-ini --config "$CONF"; fi
chown git:git "$CONF"
chmod 600 "$CONF"
run_git() {
  su-exec git:git env USER=git HOME=/data/git gitea --config "$CONF" --work-path /data/gitea --custom-path /data/gitea "$@"
}
if [ ! -f /data/gitea/.friendly-initialized ]; then
  : "${FRIENDLY_ADMIN_PASSWORD:?Set the initial password in Railway Variables}"
  run_git migrate
  if ! run_git admin user list | awk -v user="${FRIENDLY_ADMIN_USER:-customerservice-prog}" '$2==user {found=1} END {exit !found}'; then
    run_git admin user create --username "${FRIENDLY_ADMIN_USER:-customerservice-prog}" --email "${FRIENDLY_ADMIN_EMAIL:-admin@example.invalid}" --password "$FRIENDLY_ADMIN_PASSWORD" --admin --must-change-password=true
  fi
  touch /data/gitea/.friendly-initialized
fi
unset FRIENDLY_ADMIN_PASSWORD
# Only register a real Google client when both credentials are configured.
if [ -n "${GOOGLE_OAUTH_CLIENT_ID:-}" ] && [ -n "${GOOGLE_OAUTH_CLIENT_SECRET:-}" ]; then
  configure_google() (
    set -eu
    AUTH_ID="$(run_git admin auth list | awk '$2 == "Google" {print $1; exit}')"
    if [ -n "$AUTH_ID" ]; then
      run_git admin auth update-oauth --id "$AUTH_ID" --provider google --key "$GOOGLE_OAUTH_CLIENT_ID" --secret "$GOOGLE_OAUTH_CLIENT_SECRET" >/dev/null || exit 1
    else
      run_git admin auth add-oauth --name Google --provider google --key "$GOOGLE_OAUTH_CLIENT_ID" --secret "$GOOGLE_OAUTH_CLIENT_SECRET" >/dev/null || exit 1
    fi
    echo "Google OAuth source configured. Existing-account linking required."
  )
  if ! configure_google; then echo "Google OAuth configuration failed; local login is still available."; fi
fi
unset GOOGLE_OAUTH_CLIENT_SECRET GOOGLE_OAUTH_CLIENT_ID
# Import the public upstream source into the owner's private repository.
# Never reset the owner's password or run a public auto-login.
bootstrap_repo() (
  set -eu
  ADMIN="${FRIENDLY_ADMIN_USER:-customerservice-prog}"
  case "$ADMIN" in *[!a-zA-Z0-9_.-]*|'') exit 1 ;; esac
  MARKER=/data/gitea/.friendly-self-repo
  STATUS=/data/gitea/public/assets/friendly-bootstrap-status.json
  REPO_DIR="/data/git/repositories/$(printf '%s' "$ADMIN" | tr '[:upper:]' '[:lower:]')/cloning-github.git"
  PENDING=/data/gitea/conf/.friendly-import-bot
  status() {
    printf '{"initial_repository":"%s"}\n' "$1" > "${STATUS}.tmp"
    chmod 644 "${STATUS}.tmp"
    mv "${STATUS}.tmp" "$STATUS"
  }
  cleanup_pending() {
    [ -f "$PENDING" ] || return 0
    OLD="$(cat "$PENDING")"
    case "$OLD" in friendly-import-[a-f0-9]*) ;; *) return 1 ;; esac
    if run_git admin user list | awk -v name="$OLD" '$2==name{found=1} END{exit !found}'; then
      run_git admin user delete --username "$OLD" >/dev/null || return 1
    fi
    rm -f "$PENDING"
  }
  cleanup_pending || { echo "Previous bootstrap identity cleanup needs attention."; exit 1; }
  if [ -f "$MARKER" ] && [ -d "$REPO_DIR" ] && run_git_path_check="$(git --git-dir="$REPO_DIR" rev-parse --verify HEAD 2>/dev/null)"; then
    status ready
    exit 0
  fi
  status pending
  healthy=false
  for i in $(seq 1 45); do
    if curl -fsS --max-time 3 http://127.0.0.1:3000/api/healthz >/dev/null 2>&1; then healthy=true; break; fi
    sleep 2
  done
  [ "$healthy" = true ] || exit 1
  BOT="friendly-import-$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')"
  printf '%s\n' "$BOT" > "$PENDING"
  chmod 600 "$PENDING"
  tmp="$(mktemp)"
  cleanup() { rm -f "$tmp"; if ! cleanup_pending; then echo "Temporary import identity cleanup failed; will retry on restart."; fi; }
  trap cleanup EXIT
  trap 'exit 1' TERM INT
  # The bot has no interactive password. A repository-scoped token is kept in memory only.
  run_git admin user create --username "$BOT" --email "$BOT@example.invalid" --user-type bot --admin >/dev/null
  TOKEN="$(run_git admin user generate-access-token --username "$BOT" --token-name self-import --scopes write:repository --raw | tail -n 1)"
  [ -n "$TOKEN" ]
  API=http://127.0.0.1:3000/api/v1
  endpoint="$API/repos/$ADMIN/Cloning-Github"
  code="$(curl -sS --max-time 20 -o "$tmp" -w '%{http_code}' -H "Authorization: token $TOKEN" "$endpoint")"
  if [ "$code" = 404 ]; then
    payload="$(jq -cn --arg owner "$ADMIN" '{clone_addr:"https://github.com/customerservice-prog/Cloning-Github.git",repo_owner:$owner,repo_name:"Cloning-Github",description:"Friendly Git platform source code",service:"git",private:true,mirror:false}')"
    code="$(curl -sS --max-time 180 -o "$tmp" -w '%{http_code}' -H "Authorization: token $TOKEN" -H "Content-Type: application/json" -X POST "$API/repos/migrate" --data "$payload")"
    [ "$code" = 201 ] || { echo "Initial repo import returned HTTP $code"; exit 1; }
  elif [ "$code" != 200 ]; then
    echo "Initial repo verification returned HTTP $code"
    exit 1
  fi
  curl -fsS --max-time 20 -H "Authorization: token $TOKEN" "$endpoint" >"$tmp"
  jq -e --arg owner "$ADMIN" '.private == true and .empty == false and (.owner.login | ascii_downcase) == ($owner | ascii_downcase)' "$tmp" >/dev/null
  git --git-dir="$REPO_DIR" rev-parse --verify HEAD >/dev/null
  unset TOKEN
  cleanup_pending || exit 1
  touch "$MARKER"
  status ready
  echo "Initial private repository verified; temporary import identity removed."
)
# Refresh the private, server-rendered directory from the live database.
if ! sh /opt/friendly/directory-render.sh; then echo "Repository directory refresh failed; native directory remains available."; fi
# Optional cold export is performed before web or any migration can write.
if ! sh /opt/friendly/cold-export.sh; then echo "Cold export failed; existing data remains untouched."; fi
(sh /opt/friendly/seed-game.sh || echo "Maze Munch provisioning needs attention."; bootstrap_repo || echo "Initial repository import or verification remains incomplete."; sh /opt/friendly/snapshot-worker.sh || echo "Snapshot worker needs attention.") &
(sh /opt/friendly/frontend-smoke.sh || echo "Frontend asset check needs attention.") &
unset GITHUB_SNAPSHOT_TOKEN GITHUB_SNAPSHOT_INVENTORY FRIENDLY_COLD_EXPORT_RECIPIENT
unset MAZE_DEPLOY_PASSWORD
# Keep the native Gitea port unchanged. The separate download gateway is unprivileged.
COLD_DIR=/data/cold-archives
COLD_FILE="$COLD_DIR/friendly-git-2026-12-01.tar.gz.age"
if [ -f "$COLD_FILE" ] && [ ! -L "$COLD_FILE" ] && [ -f "$COLD_FILE.sha256" ] && [ ! -L "$COLD_FILE.sha256" ]; then
  (chgrp git "$COLD_DIR" "$COLD_FILE" "$COLD_FILE.sha256" && chmod 750 "$COLD_DIR" && chmod 640 "$COLD_FILE" "$COLD_FILE.sha256") || echo "Cold archive permission check needs attention."
fi
rm -f /data/gitea/public/assets/friendly-cold-gateway-status.json
su-exec git:git env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/data/git node /opt/friendly/cold-download.cjs &
(sh /opt/friendly/cold-download-smoke.sh || echo "Cold download smoke check needs attention.") &
exec su-exec git:git env USER=git HOME=/data/git GITEA_CUSTOM=/data/gitea GITEA_WORK_DIR=/data/gitea gitea --config "$CONF" --work-path /data/gitea --custom-path /data/gitea web
