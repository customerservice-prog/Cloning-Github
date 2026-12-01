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
mkdir -p /data/gitea/templates/custom /data/gitea/templates/user/dashboard /data/gitea/public/assets/js
cp /opt/friendly/dashboard.tmpl /data/gitea/templates/user/dashboard/dashboard.tmpl
cp /opt/friendly/header.tmpl /data/gitea/templates/custom/header.tmpl
cp /opt/friendly/friendly-layout.css /data/gitea/public/assets/css/friendly-layout.css
cp /opt/friendly/friendly-layout.js /data/gitea/public/assets/js/friendly-layout.js
chown -R git:git /data/gitea/templates /data/gitea/public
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
READY=/data/gitea/public/assets/friendly_ready
rm -f "$READY"
su-exec git:git env USER=git HOME=/data/git gitea --config "$CONF" --work-path /data/gitea web &
pid=$!
trap 'kill -TERM "$pid" 2>/dev/null || true' TERM INT EXIT
for i in $(seq 1 90); do
  if curl -fsS --max-time 3 http://127.0.0.1:3000/api/healthz >/dev/null 2>&1; then break; fi
  kill -0 "$pid" 2>/dev/null || exit 1
  sleep 1
done
ADMIN="${FRIENDLY_ADMIN_USER:-customerservice-prog}"
if [ ! -f /data/gitea/.friendly-self-repo ]; then
  TOKEN="$(run_git admin user generate-access-token --username "$ADMIN" --token-name "bootstrap-repository-$(date +%s)" --scopes write:repository --raw | tail -n 1)"
  [ -n "$TOKEN" ]
  API=http://127.0.0.1:3000/api/v1
  if ! curl -fsS --max-time 20 -H "Authorization: token $TOKEN" "$API/repos/$ADMIN/Cloning-Github" >/tmp/friendly-repo.json; then
    curl -fsS --max-time 120 -H "Authorization: token $TOKEN" -H "Content-Type: application/json" -X POST "$API/repos/migrate" --data "{\"clone_addr\":\"https://github.com/customerservice-prog/Cloning-Github.git\",\"repo_owner\":\"$ADMIN\",\"repo_name\":\"Cloning-Github\",\"description\":\"Friendly Git self-hosted platform source code\",\"service\":\"git\",\"private\":true,\"mirror\":false}" >/tmp/friendly-repo.json
  fi
  curl -fsS --max-time 20 -H "Authorization: token $TOKEN" "$API/repos/$ADMIN/Cloning-Github" >/tmp/friendly-repo.json
  grep -Eq '"private"[[:space:]]*:[[:space:]]*true' /tmp/friendly-repo.json
  unset TOKEN
  rm -f /tmp/friendly-repo.json
  touch /data/gitea/.friendly-self-repo
  echo "Friendly Git initial private repository verified."
fi
printf 'ready\n' > "$READY"
chmod 644 "$READY"
wait "$pid"
