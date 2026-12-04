# Changelog

All notable changes to **PRRadar** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.5.0] - 2026-12-04

### Added
- **Resizable popover height**:
  - Added a bottom drag handle with vertical resize cursor (`↕`) to freely expand or shrink the PR list height (from `200px` up to ~78% of screen height).
  - Double-click the handle to reset to default height (`400px`).
  - Persists the user's preferred height across app restarts.

## [0.4.0] - 2026-12-04

### Added
- **Working hours schedule (quiet hours)**:
  - Configurable active window (default `09:00` – `18:30`) with native macOS time pickers and an optional **Pause on weekends (Sat–Sun)** toggle in Settings.
  - Outside working hours, automatic GitHub polling and notifications are completely paused (saving battery and API calls) while manual refresh (`↻`) remains available on demand.
  - Displays a quiet `moon.zzz` icon (with no badge) in the menu bar and a paused status indicator in the popover footer.

## [0.3.0] - 2026-12-04

### Added
- **Ignored authors filter**: exclude specific GitHub usernames (comma-separated, with or without `@`) from lists, badge counts, and notifications.
- **Changed files counter**: display the number of modified files (`changedFiles`) alongside line additions/deletions on every PR row.
- **Right-click context menu** on PR rows:
  - Open **Files changed** or **Conversation** directly on GitHub
  - **Copy PR link** to clipboard
  - **Pin to top** / **Unpin** (persisted across restarts in a dedicated *Pinned* section)
  - **Snooze PR** for 2 hours, until tomorrow at 9:00, or until new commits are pushed (with a collapsible *Snoozed* section and *Unsnooze all* action)
  - **Ignore PRs by `@author`** to immediately hide an author and save them to Settings

## [0.2.2] - 2026-12-03

### Fixed
- Fixed `MenuBarExtra` popover collapsing to 0 height by replacing `LazyVStack` with `VStack` and setting explicit `minHeight` / `idealHeight` constraints on the `ScrollView`.
- Show *"All clear!"* empty state (with count of already-approved open PRs) instead of an empty scroll area when all open PRs are already approved.
- Added an explicit loading state while fetching PRs for the first time.

## [0.2.1] - 2026-12-03

### Changed
- Automatically detect bundle version from the latest Git tag (`git describe --tags --abbrev=0`) in `scripts/build-app.sh` when `--version` is not passed.

## [0.2.0] - 2026-12-03

### Added
- **Check for Updates & 1-click self-update** via the GitHub Releases API:
  - Automatic background check on launch and every 12 hours, plus manual **Check for Updates** button in Settings.
  - Inline update banner in the popover when a newer release is available.
  - Automated `.dmg` download, silent mount, bundle replacement via `ditto`, quarantine removal (`xattr -cr`), and app relaunch.

## [0.1.2] - 2026-12-02

### Fixed
- Updated GitHub Actions release workflow to use `macos-latest` runner.

## [0.1.1] - 2026-12-02

### Added
- Custom macOS HIG-style application icon (`Resources/AppIcon.icns` and `Resources/AppIcon.png`) generated via `scripts/generate-icon.swift` and bundled into `PRRadar.app`.

## [0.1.0] - 2026-12-02

### Added
- Initial release of **PRRadar**, a lightweight native macOS menu bar app (`MenuBarExtra`, SwiftUI) for monitoring GitHub Pull Requests.
- Colored menu bar badge (red for PRs missing 1 approval, orange for review requests, blue for other open team PRs, checkmark when clear).
- Priority-grouped popover (*Missing 1 approval*, *Review requested*, *Other open PRs*, *Your PRs*) with 1-click jump to `/files`.
- Dual authentication: automatic GitHub CLI (`gh auth token`) detection with fallback to Personal Access Token stored in macOS Keychain.
- Direct `repository(owner, name)` GraphQL queries for filtered repos (real-time, explicit SAML SSO errors) and org-wide GraphQL search fallback.
- Configurable macOS notifications with click-to-open and AppleScript fallback (missing 1 approval, review requested, new team PR, stale PR threshold, own PR updates, new commits on reviewed PRs).
- Automated universal (`arm64` + `x86_64`) `.dmg` build scripts and GitHub Actions release workflow.
