# Friendly Git

Private self-hosted Git forge running Gitea on Railway, with a custom light theme and independent branding.

## Deploy

Build the Dockerfile. Mount a persistent Railway volume at /data. Route HTTPS to port 3000 and set FRIENDLY_ROOT_URL to the complete public URL. Set FRIENDLY_ADMIN_USER, FRIENDLY_ADMIN_EMAIL and a unique strong FRIENDLY_ADMIN_PASSWORD in Railway Variables. The initial administrator must change their password at first login. Never commit credentials.

On the first successful launch, the app imports this source repository as a private, independent Git repository. The initial repository is not a mirror and will not automatically track GitHub. The service health endpoint is /api/healthz. Initial repository import is independent of service readiness; an import error does not block startup. Revoke the one-time, repository-scoped bootstrap-repository token from user Settings > Applications after initialization.

## Storage and operations

All Git repositories, SQLite data, configuration, attachments and LFS objects are persisted on /data. Use Railway volume backups and independent off-site Git backups. Sign-in is mandatory, public registration is disabled and repositories are forced private. Git over HTTPS is enabled, SSH and Actions runners are disabled by default. Existing GitHub repositories and deployment integrations must be migrated and tested separately before canceling paid GitHub services.

## License

Gitea is an open-source MIT-licensed project. Friendly Git is an independent deployment and theme, not affiliated with GitHub.

## Dashboard

The signed-in dashboard has a left repository sidebar, global repository search, a workspace search panel, real quick actions, open pull request list and native activity feed. It uses Gitea's native repository list and navigation routes; no AI provider is configured. The repository search and pull request panel use only the current user's permissions.

## Authentication and branding

Unauthenticated visitors are redirected to the branded sign-in page. Native Gitea authentication, CSRF protection, password change and account controls remain intact. The custom home page is a fallback. The upstream engine is pinned to 1.27.3 to maintain template compatibility.
