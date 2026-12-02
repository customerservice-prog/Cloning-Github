#!/bin/sh
# Read only the current repository directory; keep it in a server-side template.
set -eu
umask 027
DIR=/data/gitea/templates/custom
DB=/data/gitea/gitea.db
OUT="$DIR/friendly-repository-directory.tmpl"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$DIR"
# This template is never served as an asset. Only the signed-in owner can render the rows.
cat > "$TMP/fallback" <<'EOF'
{{if and .IsSigned .IsAdmin}}{{if eq .SignedUser.Name "customerservice-prog"}}
<div class="fg-directory" id="fg-directory">
  <div class="fg-directory-heading"><strong>Repositories</strong><span id="fg-directory-count"></span></div>
  <label class="fg-sr" for="fg-directory-search">Search your repositories</label>
  <input type="search" id="fg-directory-search" placeholder="Search repos..." autocomplete="off">
  <div class="fg-directory-links"><a href="{{AppSubUrl}}/github-snapshot-2026-12-01">GitHub backup</a><a href="{{AppSubUrl}}/explore/repos">View all</a></div>
  <div id="fg-directory-list">
EOF
if [ -s "$DB" ] && sqlite3 -readonly -json -cmd '.timeout 10000' "$DB" "SELECT u.name AS owner, r.name AS name, r.is_private AS private FROM repository AS r JOIN user AS u ON u.id = r.owner_id WHERE u.lower_name IN ('customerservice-prog','github-snapshot-2026-12-01') ORDER BY r.updated_unix DESC, r.id DESC;" > "$TMP/repos.json" 2>/dev/null && jq -e 'type=="array" and all(.[]; (.name|type=="string") and (.owner|type=="string"))' "$TMP/repos.json" >/dev/null; then
  jq -r '.[] | "<a class=\"fg-directory-row\" data-fg-owner=\""+(.owner|@html)+"\" data-fg-name=\""+(.name|@html)+"\" href=\"{{AppSubUrl}}/"+(.owner|@uri)+"/"+(.name|@uri)+"\"><span aria-hidden=\"true\" class=\"fg-directory-lock\">"+(if .private==1 then "&#128274;" else "&#128193;" end)+"</span><span><strong>"+(.name|@html)+"</strong><small>"+(.owner|@html)+"</small></span></a>"' "$TMP/repos.json" >> "$TMP/fallback"
else
  printf '<p class="fg-muted">Use View all or GitHub backup to browse your repositories.</p>\n' >> "$TMP/fallback"
fi
cat >> "$TMP/fallback" <<'EOF'
  </div>
  <div id="fg-directory-empty" class="fg-muted" hidden>No matching repositories.</div>
  <p id="fg-directory-status" class="fg-directory-status">Saved repository directory. Checking for updates…</p>
</div>
{{end}}{{end}}
EOF
chmod 640 "$TMP/fallback"
chown git:git "$TMP/fallback"
mv "$TMP/fallback" "$OUT"
