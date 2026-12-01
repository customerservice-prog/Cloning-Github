FROM docker.gitea.com/gitea:1
COPY startup.sh /usr/local/bin/friendly-start
COPY theme-friendly.css /opt/friendly/theme-friendly.css
COPY logo.svg /opt/friendly/logo.svg
RUN chmod 755 /usr/local/bin/friendly-start
EXPOSE 3000
ENTRYPOINT ["/usr/local/bin/friendly-start"]
