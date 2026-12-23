# GitX

<p align="center">
  <strong>A lightweight, modern native macOS Git client built with SwiftUI &amp; AppKit.</strong><br/>
  A fast, low-memory, frosted-glass alternative to Sourcetree.
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/platform-macOS%2015.5%2B-0A84FF?style=flat-square&logo=apple">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5%20%7C%20SwiftUI%20%2B%20AppKit-F05138?style=flat-square&logo=swift">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-22C55E?style=flat-square">
</p>

<p align="center">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/images/gitx-ui.jpg" alt="GitX Modern Frosted-Glass macOS Interface" width="100%">
</p>

---

## New in [v0.1.5](CHANGELOG.md#015---2026-12-23): Code Inspection & Revision Compare

Inspect any file's evolution, line-by-line authorship, and complete historical repository tree — or compare any branches, commits, tags, stashes, and working tree directly inside GitX without switching branches.

### 1. File History

**How to open** (automatically hidden for untracked files):
- Fastest: click the **clock icon** in the top-right corner of any diff header;
- Context menu: right-click any tracked file in **Changes** or **History** → **View File History**.

**Key actions**:
- Optional **Follow Renames (`--follow`)**, commit message filtering, and pagination;
- Switch between **Diff**, **Source**, and **vs Working** previews (including cross-rename diffs);
- Quick actions to **Blame** the revision, copy source, export locally, **Restore** to the working tree (with confirmation, preserving staged changes), or jump directly to the commit.

<p align="center">
  <img src="docs/images/file-history.jpg" alt="GitX File History Inspector" width="100%">
</p>

### 2. Git Blame

**How to open**: switch to **Blame** in the inspector, right-click a tracked file, or click the **blame icon** in the diff header.

**Tips & interactions**:
- Virtualized `NSTableView` attribution with a **commit-age heat strip**, merged contiguous commit blocks (short hash, author, date), and orange `WIP` highlights for uncommitted lines;
- **Click any line** to highlight all lines from the same commit and inspect its full message, author email, and actions in the bottom bar;
- **Walk back in time**: click **Blame Previous** (in the bottom bar or context menu) to inspect the earlier revision, and step back with **Back**;
- **Search & jump**: filter by code, author, or summary and step through matches with Enter or the arrow buttons.

<p align="center">
  <img src="docs/images/git-blame.jpg" alt="GitX Git Blame View" width="100%">
</p>

### 3. Historical File Tree Browser

1. Select any commit in **History**;
2. Switch the bottom-left detail switcher to **File Tree** to browse the complete repository tree at that commit;
3. Filter files with auto-expanding directories, expand/collapse all, and inspect file sizes;
4. Select any file to preview **Source** or **Diff vs Working** (with binary detection and large-file truncation notices), open its File History or Blame, copy, export, or restore it.

<p align="center">
  <img src="docs/images/historical-file-tree.jpg" alt="GitX Historical File Tree Browser" width="100%">
</p>

### 4. Branch & Revision Compare

**How to open**:
- Click **Compare** in **History** or **Compare** in **Branches** (`⌥3`);
- Right-click any local branch, remote branch, tag, or stash in the branch drawer (`⌥⌘B`) or **Branches** tab → **Compare**.

**Key actions**:
- Clean top selector pills show the branch/revision names directly and open a **searchable popover** covering local/remote branches, tags, recent commits, stashes, and the working tree — click **`⇄`** to swap direction;
- Switch between **Direct (`A..B`)** and **Branch Changes (`A...B`)** modes (PR-style diff against the merge base, excluding unrelated base commits), with live file count, `+add / -del`, and `↑ahead ↓behind` badges;
- Switch between **Files** and **Commits** on the left, filter by current or previous renamed path, toggle flat/tree views, and open nested File History or Blame right from the diff.

<p align="center">
  <img src="docs/images/branch-compare.jpg" alt="GitX Branch and Revision Compare Sheet" width="100%">
</p>

### 5. Inline Two-Commit Comparison (`⌘`-Click) & Pin as Compare Base

**Quick action 1: Inline two-commit compare**
1. Open **History** (`⌥2`) and **click** the first commit normally;
2. **Hold `⌘` (Command)** and click a second commit;
3. The graph highlights both rows, automatically tags the older commit as **Base** and the newer one as **Target**, and opens the **inline comparison panel** below;
4. Use the panel icons to swap direction, expand into the full Compare sheet, or exit (normal-clicking any commit or `⌘`-clicking a selected row also exits).

**Quick action 2: Pin as Compare Base across views**
- When two revisions are far apart or of different types (e.g., **tag vs. branch**), right-click the first item and choose **Compare → Pin as Compare Base**, then right-click the second item and choose **Compare with "..."**.

<p align="center">
  <img src="docs/images/commit-compare.jpg" alt="GitX Inline Two-Commit Comparison" width="100%">
</p>

---

## New in [v0.1.4](CHANGELOG.md#014---2026-12-23)

Release notes now display formatted headings, lists, and links. GitX closes the update dialog before restarting and pauses installation if the app cannot quit.

**Upgrading from v0.1.2 or v0.1.3?** You can upgrade directly. To avoid the old updater’s restart issue, save your work, quit GitX, and drag the new GitX.app from the DMG into Applications. If an older window stays open after an in-app update, follow the prompts in the new window to close it.

## New in [v0.1.3](CHANGELOG.md#013---2026-12-23)

### Work on two branches at once

Keep your current edits in place while you review another branch or start a fix in a separate directory.

1. Press `⌥3` and choose **Worktrees → New Worktree**. You can also right-click a branch or a commit in History to use it as the starting point.
2. Choose **New Branch**, **Existing Branch**, or **Detached HEAD**. Pick a destination and select **Open in GitX After Creating** to open the worktree in a new tab.
3. Expand the parent repository in the sidebar to switch between open worktrees. If a branch is already checked out elsewhere, use **Open Worktree** in the branch list.

Right-click a linked worktree to lock, unlock, move, or remove it. **Remove Worktree** deletes its directory and keeps the local branch by default. **Force Remove** can permanently discard uncommitted changes.

### Resolve conflicts in GitX

1. Open **Changes** (`⌥1`) and select a conflicted file. For each text block, choose **Accept Ours**, **Accept Theirs**, **Both** in either order, or **Edit**. With `diff3` markers, you can also inspect the common ancestor.
2. Choose **Save & Mark Resolved** to write and stage the file. For binary or delete/modify conflicts, choose an available file version or delete the file.
3. Once all files are resolved, use the banner to complete the merge or continue the rebase, cherry-pick, or revert. You can also abort the operation from the banner.

> During a rebase, **Ours** refers to the target base (HEAD) and **Theirs** to the commit Git is replaying.

---

## Why GitX?

Existing macOS Git clients like Sourcetree often suffer from dated interfaces and heavy memory consumption when multiple repositories stay open. **GitX** is engineered from the ground up with native SwiftUI, targeted AppKit virtualization, and the system `git` CLI to stay fast, crisp, and effortless.

### 1. Ultra-Low Memory Footprint (~76–100 MB vs. Sourcetree's 1.43 GB)

In side-by-side daily usage, GitX uses roughly **10×–18× less RAM** than Sourcetree (typically ~76 MB to just over 100 MB):

<table>
  <tr>
    <th align="center">GitX (Native SwiftUI + AppKit)</th>
    <th align="center">Sourcetree</th>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/memory-gitx.png" alt="GitX Memory Usage: 76 MB" width="400"><br/>
      <strong>76 MB</strong>
    </td>
    <td align="center">
      <img src="docs/images/memory-sourcetree.png" alt="Sourcetree Memory Usage: 1.43 GB" width="400"><br/>
      <strong>1.43 GB</strong>
    </td>
  </tr>
</table>

### 2. Modern Native macOS Interface

GitX replaces cluttered legacy panels and gray system popups with a refined **frosted-glass design system**, ambient canvas accents, seamless Light / Dark / System themes (`⇧⌘D`), custom per-repository icons, native `NSVisualEffectView`-backed **frosted-glass context menus & confirmation sheets**, and an uncluttered workspace layout that feels right at home on modern macOS.

### At a Glance: GitX vs. Sourcetree

| Feature | GitX | Sourcetree |
| :--- | :--- | :--- |
| **Memory Usage** | **~76–100 MB** (measured at 76 MB) | **1.43 GB** in the same workload |
| **UI & Theming** | Modern frosted-glass UI, glass context menus & dialogs, Light/Dark/System themes, custom repo icons | Legacy desktop layout |
| **Changelists & Patches** | IDEA-style file changelists, "Do Not Commit" protection, exclusive group commit, collapsible file tree & Unified Patch export | Staging area only |
| **Multi-Window & Tabs** | Pinned tabs, `⌃Tab` MRU switch, drag-to-tear-off windows, cross-window tab transfer & double-click titlebar zoom | Standard window tabs |
| **Diff Rendering** | AppKit `NSTableView`-virtualized diff view, inline word highlights, fast large-file truncation | Standard diff viewer |
| **Code Inspection** | File History (`--follow`), virtualized Git Blame (heat strip & back stack), full historical file tree & single-file restore | Basic log & blame |
| **Revision Compare** | Unified compare sheet (branches, remotes, tags, commits, stashes, working tree), `A..B`/`A...B` modes, `⌘`-click inline compare & pinned base | Basic two-commit diff |
| **Built-in Analytics** | Global & per-repo 53-week Contribution Heatmap, streaks, trends, contributors & hot files | Not built-in |
| **AI Commit Messages** | Built-in support for Ollama (local), OpenAI, DeepSeek & custom compatible APIs | Not built-in |
| **Real-Time Sync** | Smart `FSEvents` classification (worktree vs. `.git` metadata), preserves selection | Basic polling / refresh |
| **Auto-Updates** | Built-in GitHub Releases updater with SHA-256 verification & atomic in-place relaunch | External updater framework |
| **Sourcetree Migration** | One-click import of repositories & folder groups from `browser.plist` | — |
| **Bilingual UI** | Instant runtime switch between English & Simplified Chinese | System-level only |

---

## Core Features

- **One-Click Sourcetree Migration & Organization**: Import existing repositories and folder groups directly from `~/Library/Application Support/SourceTree/browser.plist`, batch-scan folders, clone from URLs, organize with drag-and-drop sidebar groups, assign custom repo icons, and jump anywhere with the `⌘K` Quick Switcher.
- **IDEA-Style Changelists & Patch Workflow**:
  - Group uncommitted files into custom color-coded **Changelists** alongside a dedicated **New / Unversioned** section and optional **Staging Area** mode.
  - Protect local configs or temporary debug files with **Do Not Commit** rules that remember paths and automatically re-group them on future edits.
  - Drag and drop files across changelists, toggle between flat list and **collapsible directory tree** views, and right-click groups, files, directories, or blank space via custom **frosted-glass context menus**.
  - **Exclusive group commit & draft sync**: right-click any changelist to commit only that group, auto-prefilling and preserving per-changelist commit drafts while focusing the composer.
  - Per-group or per-file **rollback**, **shelve/stash**, **open source / reveal in Finder**, and full **Unified Patch** export (`.patch` file or clipboard copy) for both tracked and untracked files.
- **Browser-Grade Multi-Tab & Multi-Window**: Keep active repositories pinned in the top tab bar, bounce between recent projects with `⌃Tab`, step across tabs with `⇧⌘[` / `⇧⌘]`, drag any tab out to tear off a standalone window, drop tabs across windows with live highlight feedback, and **double-click** blank sidebar or tab-bar titlebar areas to smoothly maximize/restore the window.
- **Visual Commit Graph & Full Git Workflow**:
  - Interactive topological multi-branch commit graph with a pinned real-time **Working Copy (WIP)** row.
  - Collapsible Branch / Stash / Tag / Worktree drawer (`⌥⌘B`).
  - File-level and **hunk-level** stage, unstage, and discard with inline word-level diff highlights.
  - Virtualized `NSTableView` diff viewer built for large files, plus fast truncation previews for oversized untracked files.
  - **Code Inspection & Historical File Tree**: Unified frosted-glass File Inspector sheet (File History with `--follow`, virtualized Git Blame with heat strip and previous-revision stack) plus a full repository **File Tree** browser inside Commit History with source preview, diff vs. working tree, export, and restore.
  - **Branch & Revision Compare**: Compare any two branches, remotes, tags, commits, stashes, or the working tree in a unified frosted-glass sheet (`A..B` / `A...B` with searchable endpoint pickers), plus `⌘`-click **inline two-commit comparison** and **Pin as Compare Base** actions across views.
  - Amend, Cherry-pick, Revert, Reset, Merge, Pull (with optional rebase), Push (with tags / force-with-lease), Fetch (prune), and one-click **Fetch All** (`⇧⌘F`).
- **Smart Real-Time Refresh (`FSEvents`)**: Native macOS `FSEvents` watcher that separates worktree edits from `.git` metadata updates, ignores transient `.lock` / `objects/` churn, automatically syncs external CLI/IDE commits, and preserves your active commit selection.
- **Zero-Dependency Auto-Updates**: Checks GitHub Releases automatically on launch (configurable in Settings) or on demand from the app menu, displaying release notes in a frosted-glass update sheet, verifying downloaded `.dmg` packages via **SHA-256**, cleaning quarantine attributes, and performing atomic in-place app replacement & relaunch (with safe manual fallback outside writable install targets).
- **Contribution Analytics & Insights**: Dedicated Global and per-repository dashboards powered by a single-`Canvas` 53-week Contribution Heatmap, current & longest streaks, 12-week commit trends, contributor breakdowns, and hot-file churn rankings.
- **Built-in AI Commit Assistant**: Optional LLM integration supporting **Ollama (local)**, **OpenAI**, **DeepSeek**, and any custom OpenAI-compatible API endpoint to generate clean Conventional Commits messages straight from your checked changelist files or staged diff.
- **100% Native System `git` Compatibility**: Runs non-sandboxed and delegates Git operations to your system `git` CLI — seamlessly honoring existing SSH keys/agents, GPG signing, `~/.gitconfig`, Git Hooks, and Git LFS.
- **Instant Bilingual UI**: Switch between English and Simplified Chinese on the fly in Settings (`⌘,`) with full persistence.

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘K` | Quick Switch Repository |
| `⌃Tab` | Switch to Previous (MRU) Repository |
| `⇧⌘[` / `⇧⌘]` | Previous / Next Open Tab |
| `⇧⌘W` | Close Current Repository Tab |
| `⌘1` / `⌘2` | Global Overview / Statistics |
| `⌥1` / `⌥2` / `⌥3` / `⌥4` | Changes / History / Branches & Stashes / Repository Stats |
| `⌘ + Click Commit` | Select two commits in History for inline comparison |
| `⌘C` | Copy selected lines in Diff, Historical Source, or Blame views |
| `Esc` | Close File History, Blame, or Compare sheet |
| `⌘\` | Toggle Sidebar |
| `⌥⌘B` | Show / Hide Branch Drawer |
| `⇧⌘D` | Toggle Dark / Light Mode |
| `⌘N` | New Window |
| `⇧⌘O` | Add Local Repository |
| `⇧⌘N` | Clone from URL |
| `⌘R` | Refresh All Repositories |
| `⇧⌘F` | Fetch All Repositories |
| `⌘,` | Open Settings |

---

## Requirements & Installation

### System Requirements

- **macOS 15.5** or later
- System `git` installed (pre-installed with Xcode Command Line Tools)
- **Xcode 16+** (only required when building from source)

### Option 1: Install from GitHub Releases (Recommended)

1. Download the latest `GitX-v*.dmg` from the [Releases](https://github.com/zcnovice/GitX/releases) page.
2. Open the `.dmg` and drag **GitX.app** into your `/Applications` folder.
3. Because open-source builds may be distributed without Apple Developer ID notarization, if macOS displays *"cannot be verified"* or *"is damaged"* on first launch, remove the quarantine attribute and relaunch:

```bash
xattr -cr /Applications/GitX.app
```

4. Once installed in `/Applications`, future releases can be checked, verified (SHA-256), and installed directly from inside GitX (**GitX → Check for Updates...** or **Settings → Software Updates**).

### Option 2: Build from Source

```bash
git clone https://github.com/zcnovice/GitX.git
cd GitX
open GitX/GitX.xcodeproj
```

Select the **GitX** scheme in Xcode and press `⌘R` to build and run.

Or run unit and integration tests from the terminal:

```bash
xcodebuild test -project GitX/GitX.xcodeproj -scheme GitX -destination 'platform=macOS' -only-testing:GitXTests
```

> **Note on App Sandbox**: GitX intentionally disables App Sandbox so it can invoke system `git`, read `~/.ssh` and `~/.gitconfig`, and execute repository Git Hooks without restriction.

---

## Project Structure

```text
GitX/
├── GitX/
│   ├── Assets.xcassets/       # AppIcon and AccentColor
│   ├── DesignSystem/          # Theme, GlassContextMenu, GlassConfirmSheet
│   ├── Models/                # AppSettings, ChangeList, ContributionStats, GitBranch, GitCommit, GitCompare, GitDiff,
│   │                          # GitConflict, GitFileChange, GitFileInspection, GitWorktree, Repository
│   ├── Services/              # GitRunner, GitService, AppUpdateService, DiffParser, CommitGraphLayout,
│   │                          # DirectoryWatcher, StatsService, AICommitService, SourcetreeImporter,
│   │                          # RepoStorePersistence, RepoIconCache, Localization
│   ├── State/                 # AppStore, WindowSession, RepositoryWorkspaceModel
│   ├── Views/
│   │   ├── Dashboard/         # GlobalDashboardView
│   │   ├── Settings/          # SettingsView
│   │   ├── Sheets/            # CompareRevisionsSheet, FileInspectorSheet, ChangeListSheet, UpdateSheet, CloneRepoSheet,
│   │   │                      # QuickSwitcherOverlay, RepoActionSheets, ScanReposSheet, SourcetreeImportSheet, WorktreeSheets
│   │   ├── Sidebar/           # SidebarView
│   │   ├── Stats/             # ContributionHeatmapView, StatsDashboardView
│   │   ├── Workspace/         # ActiveRepoTabBar, BlameTableView, BranchesStashesView, ChangesView, DiffView,
│   │   │                      # HistoricalCodeView, HistoryView, ConflictResolverView, RepoRefDrawerView, RepositoryWorkspaceView
│   │   ├── MainView.swift
│   │   └── WindowTitlebarInteraction.swift
│   ├── ContentView.swift
│   ├── GitX.entitlements
│   └── GitXApp.swift
├── GitXTests/                 # Unit and integration tests
├── GitXUITests/               # UI tests
└── GitX.xcodeproj
```

---

## Documentation & Contributing

- [User Guide (Chinese, `docs/USER_GUIDE.md`)](docs/USER_GUIDE.md) — complete visual handbook covering every feature, version introduced (`v0.1.0`–`v0.1.5`), and keyboard shortcuts.
- [Changelog](CHANGELOG.md) — version history and recent improvements.
- [Contributing Guide](CONTRIBUTING.md) — build setup, coding guidelines, and pull request checklist.

## License

This project is licensed under the **MIT License** — Copyright (c) 2026 zcnovice. See the [LICENSE](LICENSE) file for full details.
