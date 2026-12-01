FROM docker.gitea.com/gitea:1.27.3
RUN apk add --no-cache curl
COPY startup.sh /usr/local/bin/friendly-start
COPY theme-friendly.css /opt/friendly/theme-friendly.css
COPY logo.svg /opt/friendly/logo.svg
COPY dashboard.tmpl header.tmpl friendly-layout.css friendly-layout.js signin.tmpl home.tmpl /opt/friendly/
RUN chmod 755 /usr/local/bin/friendly-start
EXPOSE 3000
ENTRYPOINT ["/usr/local/bin/friendly-start"]
