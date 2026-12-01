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

## Google sign-in
Create a Google Auth Platform OAuth client of type Web application. Use this authorized redirect URI exactly:
https://friendly-git-production.up.railway.app/user/oauth2/Google/callback
Store the Google client ID and secret as GOOGLE_OAUTH_CLIENT_ID and GOOGLE_OAUTH_CLIENT_SECRET in Railway Variables, never in source code. On deployment the native Google authentication source is created or updated. Self-registration stays disabled, and existing accounts require password-confirmed account linking. Password login remains available. The Google button appears only after a source is configured.

## Workflows and security
Actions and packages are enabled at the server level. The supplied .gitea/workflows/quality.yml performs shell syntax and basic tracked-file credential checks. An isolated compatible Gitea runner must be registered before workflows can execute. Never run untrusted workflow jobs on the Git server host or mount its repository volume into a runner. The scan is limited to selected secret patterns in the current commit, not full history, dependencies, or GitHub Advanced Security. Deployment links for the platform repository point to the real Railway project. Integrated AI agents require a separately configured provider and scoped permissions.

## Temporary guest preview
The public home route shows a read-only dashboard preview by default. It contains no actual repository, user, pull request, or activity records. All real private repository access and modifying operations still require authentication. To restore a mandatory login homepage, set FRIENDLY_LANDING_PAGE=login in Railway Variables and redeploy. 

## Dashboard parity audit
See docs/PARITY-AUDIT.md for the reference comparison, route coverage, implementation details and limitations.

## Public demonstration
Guest navigation includes read-only sample repository, code, issue, pull request, workflow and settings views. They are separate from the private native repository routes. No private user records are copied into these pages. The initial private platform repository import uses a temporary token-only bootstrap identity, removed after verification, and does not change the owner's password. The bootstrap status asset reports only readiness, not repository contents or credentials.
