FROM docker.gitea.com/gitea:1.27.3
RUN apk add --no-cache curl jq
COPY startup.sh /usr/local/bin/friendly-start
COPY theme-friendly.css /opt/friendly/theme-friendly.css
COPY logo.svg /opt/friendly/logo.svg
COPY dashboard.tmpl header.tmpl friendly-layout.css friendly-layout.js signin.tmpl home.tmpl native-navbar.tmpl repo-header.tmpl repo-home.tmpl repo-view-content.tmpl repo-view-list.tmpl repo-sidebar-top.tmpl repo-sidebar-bottom.tmpl LICENSE.gitea footer-content.tmpl /opt/friendly/
COPY preview /opt/friendly/preview
RUN chmod 755 /usr/local/bin/friendly-start && sh -n /usr/local/bin/friendly-start
EXPOSE 3000
ENTRYPOINT ["/usr/local/bin/friendly-start"]
