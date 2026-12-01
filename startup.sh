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
CONF=/data/gitea/conf/app.ini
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

[security]
INSTALL_LOCK = true
SECRET_KEY = $SECRET_KEY
INTERNAL_TOKEN = $INTERNAL_TOKEN
REVERSE_PROXY_LIMIT = 1
PASSWORD_MIN_LENGTH = 12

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
ENABLED = false

[log]
MODE = console
LEVEL = Info
EOF
fi
chown git:git /data /data/git /data/git/repositories /data/gitea /data/gitea/conf /data/gitea/public /data/gitea/public/assets /data/gitea/public/assets/css /data/gitea/public/assets/img /data/gitea/log "$CONF" /data/gitea/public/assets/css/theme-friendly.css /data/gitea/public/assets/img/logo.svg /data/gitea/public/assets/img/favicon.svg
chmod 600 "$CONF"
run_git() {
  su-exec git:git env USER=git HOME=/data/git gitea --config "$CONF" --work-path /data/gitea "$@"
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
exec su-exec git:git env USER=git HOME=/data/git gitea --config "$CONF" --work-path /data/gitea web
