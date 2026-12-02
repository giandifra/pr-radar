# PRRadar

A lightweight, native macOS menu bar app (`MenuBarExtra`, SwiftUI) that monitors your GitHub organization or repositories for open Pull Requests — highlighting PRs **missing 1 approval** so teams unblock reviews faster without inbox or chat noise.

Zero third-party dependencies. Built with Swift Package Manager and the GitHub GraphQL API.

---

## Features

- **Colored menu bar badge** — shows actionable PR counts at a glance:
  - **Red**: PRs missing 1 approval (*quick wins*)
  - **Orange**: PRs where your review was explicitly requested
  - **Blue**: other open team PRs awaiting review
  - **Checkmark**: inbox zero
- **Priority-grouped popover**:
  1. **Missing 1 approval** — sorted by passing CI and smallest diff first
  2. **Review requested** — PRs explicitly assigned to you
  3. **Other open PRs** — newest first, collapsible
  4. **Your PRs** — shows a *Ready to merge* badge once required approvals are met
- **1-click review** — clicking any PR opens directly on the `/files` tab (configurable).
- **High-signal macOS notifications** (each toggleable in Settings):
  - PR enters *missing 1 approval* state
  - Your review is requested
  - New team PR opened
  - Stale PR sitting with 0 approvals past a configurable threshold (`2h / 4h / 8h / 24h`)
  - Updates on your own PRs (*ready to merge*, *changes requested*, *CI failing*)
  - New commits pushed to a PR you already reviewed (including when approvals are dismissed on push)
- **Smart GitHub querying** — uses direct `repository(owner, name)` GraphQL queries when specific repos are configured (real-time, zero search-index lag, explicit SAML SSO error reporting), and falls back to GraphQL search for org-wide monitoring.
- **Anti-noise filters** — ignores Draft PRs and bots (`dependabot`, `renovate`, `[bot]`) by default.

---

## Requirements

- macOS 13.0 (Ventura) or later
- Swift 5.9+ (Xcode or Command Line Tools)

---

## Quick Start

### Run directly from Terminal
```bash
git clone <your-repo-url>
cd PRRadar
swift run
```

### Build a standalone `PRRadar.app` bundle
Building the `.app` bundle enables native macOS `UNUserNotificationCenter` notifications (with click-to-open) and ad-hoc signs the app:

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/PRRadar.app
```

To launch automatically at login, copy `dist/PRRadar.app` to `/Applications` and add it in **System Settings → General → Login Items**.

### Create a shareable `.dmg`
```bash
chmod +x scripts/build-dmg.sh
./scripts/build-dmg.sh
```

> **Note for teammates installing a shared `.dmg`:** since ad-hoc signed apps aren't notarized with an Apple Developer ID, run `xattr -cr /Applications/PRRadar.app` once after dragging the app into `/Applications`.

---

## GitHub Authentication

PRRadar never stores credentials in the repository or plain text files. It supports two authentication methods:

1. **GitHub CLI (`gh`) — automatic (recommended)**  
   If you are already authenticated via `gh auth login`, PRRadar automatically resolves your token using `gh auth token`.
2. **Personal Access Token (PAT) — stored in macOS Keychain**  
   Open **Settings (gear icon)** → paste a classic PAT with `repo` and `read:org` scopes → click **Save PAT in Keychain**.

> **Organizations using SAML SSO:** make sure your token is authorized for your organization (**GitHub Settings → Developer settings → Personal access tokens → Configure SSO → Authorize**).

---

## Project Structure

```text
PRRadar/
├── Package.swift
├── scripts/
│   ├── build-app.sh          # Release build + .app bundle + ad-hoc codesign
│   └── build-dmg.sh          # Creates compressed dist/PRRadar.dmg
└── Sources/PRRadar/
    ├── PRRadarApp.swift      # MenuBarExtra entry point (LSUIElement accessory app)
    ├── Models/
    │   └── PullRequest.swift
    ├── Services/
    │   ├── AuthService.swift
    │   ├── GitHubService.swift
    │   ├── KeychainHelper.swift
    │   └── NotificationService.swift
    ├── State/
    │   ├── PRStore.swift
    │   └── SettingsStore.swift
    └── Views/
        ├── MenuBarLabelView.swift
        ├── PopoverView.swift
        ├── PRRowView.swift
        └── SettingsView.swift
```

---

## License

MIT
