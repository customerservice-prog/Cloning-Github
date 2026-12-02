FROM node:22-alpine AS maze-test
WORKDIR /game
COPY maze-munch/ .
RUN npm test
FROM docker.gitea.com/gitea:1.27.3
RUN apk add --no-cache curl jq age sqlite nodejs
COPY startup.sh /usr/local/bin/friendly-start
COPY theme-friendly.css /opt/friendly/theme-friendly.css
COPY logo.svg /opt/friendly/logo.svg
COPY dashboard.tmpl header.tmpl friendly-layout.css friendly-layout.js signin.tmpl home.tmpl native-navbar.tmpl repo-header.tmpl repo-home.tmpl repo-view-content.tmpl repo-view-list.tmpl repo-sidebar-top.tmpl repo-sidebar-bottom.tmpl LICENSE.gitea footer-content.tmpl /opt/friendly/
COPY preview /opt/friendly/preview
COPY --from=maze-test /game /opt/friendly/maze-munch
COPY seed-game.sh snapshot-worker.sh cold-export.sh directory-render.sh frontend-smoke.sh native-footer.tmpl /opt/friendly/
RUN sh -n /opt/friendly/directory-render.sh && sh -n /opt/friendly/frontend-smoke.sh && node --check /opt/friendly/friendly-layout.js
RUN chmod 755 /usr/local/bin/friendly-start && sh -n /usr/local/bin/friendly-start && sh -n /opt/friendly/seed-game.sh && sh -n /opt/friendly/snapshot-worker.sh && sh -n /opt/friendly/cold-export.sh
COPY cold-download.cjs cold-download.test.cjs cold-download-smoke.sh /opt/friendly/
RUN node --check /opt/friendly/cold-download.cjs && node --test /opt/friendly/cold-download.test.cjs && sh -n /opt/friendly/cold-download-smoke.sh
EXPOSE 3000 3001
ENTRYPOINT ["/usr/local/bin/friendly-start"]
