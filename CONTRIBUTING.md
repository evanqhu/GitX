# Contributing to GitX

Thank you for your interest in contributing to **GitX**! We welcome bug reports, feature suggestions, documentation improvements, and pull requests.

## Prerequisites

- **macOS 15.5** or later
- **Xcode 16+**
- System `git` CLI available in your environment

## Getting Started

1. **Fork & Clone** the repository:
   ```bash
   git clone https://github.com/<your-username>/GitX.git
   cd GitX
   ```
2. **Create a Feature Branch**:
   ```bash
   git checkout -b feat/your-feature-name
   ```
3. **Open in Xcode**:
   ```bash
   open GitX/GitX.xcodeproj
   ```
   Select the **GitX** scheme and press `⌘R` to build and run.
4. **Run the Test Suite**:
   ```bash
   xcodebuild test -project GitX/GitX.xcodeproj -scheme GitX -destination 'platform=macOS' -only-testing:GitXTests
   ```

## Testing Worktrees and Conflict Resolution

Run these Swift Testing suites from the repository root when changing worktree management or conflict resolution.

```bash
xcodebuild test -project GitX/GitX.xcodeproj -scheme GitX -destination 'platform=macOS' \
  -only-testing:GitXTests/GitWorktreeParserTests \
  -only-testing:GitXTests/AppStoreWorktreeHierarchyTests \
  -only-testing:GitXTests/GitWorktreeIntegrationTests \
  -only-testing:GitXTests/ConflictParserTests \
  -only-testing:GitXTests/GitConflictResolutionIntegrationTests
```

The integration tests use temporary Git repositories. For manual UI checks, use a disposable repository as well.

- **Worktrees** — Create a linked worktree, open it in a second window, and check that it appears under its parent without increasing the global repository count. Move it and verify that the sidebar opens the new path.
- **Conflicts** — Merge two branches that edit the same line. Check that **Save & Mark Resolved** stages the file and **Complete Merge** stays disabled until the last conflict is resolved. Repeat with a fresh conflict and verify that **Abort Merge** restores the pre-merge state.

## Commit & Branch Guidelines

We follow [Conventional Commits](https://www.conventionalcommits.org/):

- `feat(<scope>): ...` — new user-facing feature
- `fix(<scope>): ...` — bug fix
- `perf(<scope>): ...` — performance improvement
- `style(<scope>): ...` — visual / design-system adjustment
- `refactor(<scope>): ...` — code restructuring without behavior change
- `test(<scope>): ...` — unit or integration tests
- `docs(<scope>): ...` — documentation updates
- `chore(<scope>): ...` — build or repository maintenance

## Development Guidelines

- **Keep it native & lightweight**: Prefer SwiftUI for standard views and AppKit virtualization (such as `NSTableView` or `Canvas`) for large datasets, keeping memory usage low and scrolling fluid.
- **Non-sandboxed `git` CLI architecture**: Route Git operations through `GitRunner` / `GitService` rather than reimplementing Git internals, so users keep full SSH, GPG, Hooks, and LFS compatibility.
- **Bilingual UI (`en` & `zh-CN`)**: All user-facing strings should use `L10n` / `lang.t("中文", "English")` so runtime language switching stays consistent across the entire app.
- **Design System consistency**: Reuse the frosted-glass components and tokens in `GitX/GitX/DesignSystem/` (`Theme.swift`, `GlassContextMenu.swift`, `GlassConfirmSheet.swift`) for both Light and Dark modes instead of raw legacy system menus or alerts.
- **Privacy & Security**: Never commit credentials, tokens, `.env` files, personal absolute paths (`/Users/...`), or private repository screenshots.
- **Tests**: Add or update unit tests in `GitX/GitXTests/` for parser, layout, persistence, refresh, or state-management changes.

## Pull Request Checklist

- [ ] Code builds cleanly in Xcode with no new warnings or errors.
- [ ] All relevant tests pass via `xcodebuild test`.
- [ ] Both Light and Dark themes have been checked for any UI changes.
- [ ] Any new user-facing text supports both English and Simplified Chinese.
- [ ] No sensitive data, local absolute paths, or build artifacts (`.dmg`, `DerivedData/`) are included.
- [ ] PR description clearly summarizes what changed and why (attach screenshots for UI changes).

## License

By contributing to GitX, you agree that your contributions will be licensed under the [MIT License](LICENSE).
