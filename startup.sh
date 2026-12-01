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
mkdir -p /data/gitea/templates/base /data/gitea/templates/repo
cp /opt/friendly/footer-content.tmpl /data/gitea/templates/base/footer_content.tmpl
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
# The web server must remain available regardless of migration outcome.
bootstrap_repo() (
  set -eu
  ADMIN="${FRIENDLY_ADMIN_USER:-customerservice-prog}"
  MARKER=/data/gitea/.friendly-self-repo
  [ ! -f "$MARKER" ] || exit 0
  for i in $(seq 1 60); do
    if curl -fsS --max-time 3 http://127.0.0.1:3000/api/healthz >/dev/null 2>&1; then break; fi
    sleep 2
  done
  TOKEN="$(run_git admin user generate-access-token --username "$ADMIN" --token-name "bootstrap-repository-$(date +%s)" --scopes write:repository --raw | tail -n 1)"
  [ -n "$TOKEN" ]
  API=http://127.0.0.1:3000/api/v1
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT
  if ! curl -fsS --max-time 15 -H "Authorization: token $TOKEN" "$API/repos/$ADMIN/Cloning-Github" >"$tmp"; then
    curl -fsS --max-time 120 -H "Authorization: token $TOKEN" -H "Content-Type: application/json" -X POST "$API/repos/migrate" --data "{\"clone_addr\":\"https://github.com/customerservice-prog/Cloning-Github.git\",\"repo_owner\":\"$ADMIN\",\"repo_name\":\"Cloning-Github\",\"description\":\"Friendly Git platform source code\",\"service\":\"git\",\"private\":true,\"mirror\":false}" >"$tmp"
  fi
  curl -fsS --max-time 15 -H "Authorization: token $TOKEN" "$API/repos/$ADMIN/Cloning-Github" >"$tmp"
  grep -Eq '"private"[[:space:]]*:[[:space:]]*true' "$tmp"
  touch "$MARKER"
  echo "Friendly Git initial private repository verified."
)
(bootstrap_repo || echo "Initial repository import could not be verified. Web service remains available; retry via Import repository.") &
exec su-exec git:git env USER=git HOME=/data/git GITEA_CUSTOM=/data/gitea GITEA_WORK_DIR=/data/gitea gitea --config "$CONF" --work-path /data/gitea --custom-path /data/gitea web
