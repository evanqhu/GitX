# Changelog

All notable changes to **GitX** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.1] - 2026-12-22

### Added
- **Smart `FSEvents` Refresh**: Classified filesystem monitoring distinguishing worktree changes from `.git` metadata/ref events, ignoring transient `.lock` and `objects/` churn, with foreground ref-fingerprint checks, automatic external commit syncing, selection preservation, and automatic relative-time refresh.
- **Custom Repository Icons**: Support for setting, scaling, caching, replacing, resetting, and cleaning up custom per-repository icons across the sidebar, tab bar, dashboard, and workspace.
- **Full Runtime Bilingual Support (EN / 简体中文)**: Added localization infrastructure with persisted language preference, legacy settings decoding compatibility, localized date formatting, and complete Chinese/English coverage across dashboard, workspace, stats charts, and sheets.
- **Borderless Frosted-Glass Settings Window**: Added dedicated Settings entry button and redesigned the Settings window with frosted-glass styling.
- **Open-Source Documentation & Licensing**: Added bilingual `README.md` / `README.zh-CN.md` with UI and memory comparison screenshots, `CONTRIBUTING.md`, `CHANGELOG.md`, and MIT `LICENSE`.
- **Unit Tests**: Added coverage for `FSEvents` path classification, external commit sync & selection preservation, custom repository icon lifecycle, and language switching persistence.

### Changed
- **Global Frosted-Glass UI Unification**: Extended the design system with unified glass buttons, text inputs, filter capsules, and sheet containers; refined proportions and row spacing across the main shell, sidebar, active tab bar, overview, stats, workspace subviews, and all modal sheets.

## [0.1.0] - 2026-12-22

### Added
- **Native macOS Architecture**: SwiftUI + AppKit hybrid app powered by async system `git` CLI execution (`GitRunner` + `GitService`) with App Sandbox disabled for full SSH, GPG, Hooks, and LFS compatibility.
- **Modern Frosted-Glass Design System**: Light, Dark, and System theme modes with AppKit appearance synchronization, ambient canvas accents, and quick theme switcher.
- **Multi-Tab & Multi-Window Workspace**: Top active repository tab bar with pinned tabs, MRU quick switch (`⌃Tab`), smooth horizontal scrolling, drag-to-tear-off into standalone windows, and cross-window tab transfer with live drop-target highlights (`WindowSession`).
- **Workspace & Visual Commit Graph**: Repository workspace defaulting to Commit History with a pinned real-time Working Copy (WIP) row, collapsible Branch/Stash/Tag drawer (`⌥⌘B`), topological multi-branch graph layout, and full branch/tag/stash/commit actions.
- **Virtualized Diff & Hunk Staging**: AppKit `NSTableView`-virtualized diff renderer for large files, inline word-level diff highlights, fast truncation previews for oversized untracked files, and hunk-level stage/unstage/discard operations.
- **Sidebar Grouping & Sourcetree Migration**: Drag-and-drop repository grouping in the sidebar, folder scanning, URL cloning, `⌘K` Quick Switcher, and one-click import from Sourcetree's `browser.plist`.
- **Analytics & Contribution Heatmap**: Global and per-repository statistics dashboards with a single-`Canvas` 53-week Contribution Heatmap, current/longest streaks, weekly trend charts, author distribution, and hot-file rankings.
- **AI Commit Message Generator**: Optional OpenAI-compatible commit message generation supporting Ollama (local), OpenAI, DeepSeek, and custom endpoints.
- **App Icon**: Added frosted-glass macOS `AppIcon`.
- **Tests**: Added unit and integration tests covering diff parsing, graph layout, Porcelain v2 parsing, stats calculation, Sourcetree import, tab management, multi-window tear-off/transfer, theme persistence, and large untracked file truncation.

### Performance
- Combined repository status queries and moved diff/large-file preview parsing to background threads.
- Implemented lazy workspace loading, cached lists, virtualized file lists, and single-`Canvas` heatmap rendering with isolated hover states.
- Eliminated top tab bar horizontal-scroll reflow jitter and high-frequency window tracking.

### Fixed
- Fixed macOS sidebar drag-and-drop repository grouping and stale dimmed row opacity after dragging.
- Fixed vertical text wrapping on history branch range controls and truncated stats labels in the sidebar.
- Fixed tab bar layout expansion and replaced drag handling with a native mouse-tracking engine for reliable tear-off and cross-window transfers.
