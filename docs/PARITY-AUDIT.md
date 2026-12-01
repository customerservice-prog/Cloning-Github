# Friendly Git parity audit — December 1, 2026

Reference: owner's signed-in GitHub dashboard and Tax-eye repository. Actual Friendly Git public guest dashboard inspected through the browser tab. Screenshots normalized to equal widths: reference content approximately 54% of viewport; previous Friendly Git content approximately 70%. The dashboard layouts differed even though both sidebars occupied approximately 25%. The guest dashboard must never leak signed-in project data.

## Changes in this release
- Narrow desktop main column; compact header; pinned homepage selection; dismissible pin explanation; shorter repository-sidebar controls.
- Search toolbar with real repository, code, issue and PR routes; signed-in repository scope using native `/repo/search`.
- Command palette with Ctrl/Cmd+K, slash focus, actual destinations and a guest create menu.
- Separate pull request and issue panels; recent work from native authenticated HTML pages; safe text-only extraction; no access tokens in JS; correct empty and unavailable states.
- Dismissible import notice; actual platform changelog; real native feed with local Home/Feed preference.
- Styling for repository list, issue and pull request lists, settings and create repository pages.

## Route audit and limitations
Checked GitHub repository metadata, tree, branches, issues, pull requests and releases via its authenticated connector. Checked GitHub dashboard and prior Tax-eye repository from open tabs. Compared Gitea 1.27.3 upstream web routing, templates and JSON search implementation: `/`, `/explore/repos`, `/explore/code`, `/repo/search`, `/repo/create`, `/repo/migrate`, `/issues`, `/pulls`, `/notifications`, user settings and native repository pages. The public site preserves sign-in requirements for private code and writes. Browser tab reading does not click or navigate; authenticated page-by-page UI verification is still required. GitHub's Copilot, enterprise-grade security scanning, Codespaces, runner execution, and fully automatic Railway deploy integration are not equivalent. Agent button opens a clearly marked configuration-status dialog, not a pretend AI. No existing GitHub projects are copied into the public guest dashboard.
