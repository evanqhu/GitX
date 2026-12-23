# GitX — Git Worktree 可视化管理开发功能文档（AI 开发执行规格书）

> **用途说明**：本文档为 GitX 原生 macOS 客户端（SwiftUI + AppKit，macOS 15.5+）实现 **Git Worktree 可视化管理** 的完整工程规格书。所有产品与架构决策均已落定（采用 **方案 A：Worktree 挂载在主仓库下作为可折叠子项**），可直接交由 AI 编程助手按阶段逐项实现与验收。

---

## 1. 背景与核心目标

Git Worktree 允许同一 Git 仓库同时将多个分支检出到不同本地目录，共享底层 `.git` 对象库与提交历史，同时各自拥有独立的工作区与暂存区。

本功能面向以下高频研发场景：
1. **多任务并行开发**：在特性分支开发中随时针对 `main` 拉起热修或评审 Worktree，免去 `git stash` 与频繁切分支引发的重新构建。
2. **多 Agent / 多窗口并行协作**：配合 GitX 现有的**多标签页与多窗口分离能力**，为不同 Worktree 开启独立 Tab 或独立窗口，同时查看 Diff、管理变更列表（Changelists）、执行 AI 提交。
3. **可视化状态与防踩坑**：统一展示所有工作树的路径、分支、未提交改动数、领先/落后数、锁定状态与目录缺失状态，并拦截对「已被其他 Worktree 占用分支」的无效 Checkout。

---

## 2. 已落定的产品与架构决策（无需再次询问）

1. **Worktree 归属与侧边栏呈现（方案 A）**：
   - 在 `SavedRepository` 中新增可选持久化字段 `parentRepositoryId: UUID?`（默认 `nil`，完全向后兼容既有 JSON 编解码）。
   - 主仓库：`parentRepositoryId == nil`；关联打开的 Linked Worktree：`parentRepositoryId == mainRepo.id`。
   - **侧边栏（`SidebarView`）**：主分组列表、置顶列表、仓库计数仅统计 `topLevelRepositories`（`parentRepositoryId == nil`），不污染主分组；当某主仓库存在已打开/已关联的 Worktree 子项时，在主仓库行下方以**可折叠缩进子行**展示（默认折叠；当子项处于选中态或命中侧边栏搜索词时自动展开）。
   - **标签页与多窗口（`ActiveRepoTabBar`、`WindowSession`、`MainView`）**：Linked Worktree 复用完整的 `SavedRepository` 与 `RepositoryWorkspaceModel`，原生支持 Tab 栏打开、固定 Tab、`⌃Tab` 切换、拖出独立窗口。
   - **去重隔离**：
     - 全局统计（`AppStore.loadGlobalStats`）仅统计 `topLevelRepositories`，避免共享提交历史被重复计数。
     - 批量抓取（`AppStore.fetchAllRepositories`）仅对 `topLevelRepositories` 执行 `git fetch`，避免对同一对象库重复并发抓取。
     - 全局总览（`GlobalDashboardView`）的仓库总数与卡片列表仅展示 `topLevelRepositories`。
     - 快速切换（`QuickSwitcherOverlay`，`⌘K`）保留搜索全部 `repositories`，使已关联的 Worktree 可一键直达，并在条目上显示 `Worktree` 徽章。
2. **默认新建目录策略**：
   - 默认在主仓库的**同级目录**推导路径：`../<主仓库目录名>-<分支名中 / 替换为 ->`（例如仓库在 `~/Code/XCode/GitX`，新建分支 `feat/worktree-ui`，默认目录为 `~/Code/XCode/GitX-feat-worktree-ui`）。
   - 表单支持手动编辑完整路径，或点击「浏览...」通过 `NSOpenPanel` 选择父目录后自动拼接子目录名。
3. **功能范围（完整版一次落地）**：
   - 完整实现：`list` 列表与异步状态补全、`add`（3 种模式）、`open`（当前窗口 Tab / 新窗口 / Finder / 终端）、`lock/unlock`（支持原因）、`move`、`remove`（支持 `--force` 与可选同步删除分支）、`prune`、左侧 `RepoRefDrawerView` 联动、分支占用冲突拦截与跳转、顶部 Linked Worktree 徽章、`DirectoryWatcher` 跨 Worktree 实时刷新。

---

## 3. 项目工程约束与设计规范（开发必读）

- **工程自动发现**：`GitX/GitX.xcodeproj` 使用 `PBXFileSystemSynchronizedRootGroup`（`objectVersion = 77`），在 `GitX/GitX/` 和 `GitX/GitXTests/` 下新增 `.swift` 文件会由 Xcode 自动纳入目标，**禁止手动编辑 `project.pbxproj`**。
- **App Sandbox**：当前已关闭，可直接执行系统 `git` 命令及通过 `NSOpenPanel` 访问任意本地目录。
- **双语国际化**：所有面向用户的文本必须使用 `lang.t("中文", "English")`（视图层）或 `L10n.t("中文", "English")`（Model/Service 层），禁止硬编码单一语言。
- **主题与毛玻璃视觉体系**：
  - 全部弹窗使用 `GlassSheetContainer` + `GlassSheetBadgeIcon` + `GlassFieldRow` + `GlassHairlineDivider`（参考 `GitX/GitX/Views/Sheets/RepoActionSheets.swift`）。
  - 破坏性确认操作必须使用 `GlassConfirmSheet` / `GlassConfirmDialogData`（`GitX/GitX/DesignSystem/GlassConfirmSheet.swift`）或自定义 `GlassSheetContainer`（需要复选框选项如“强制移除/同时删除分支”时），**禁止新增原生系统丑弹窗**。
  - 列表项右键/更多菜单优先使用 `GlassContextMenu`（`GitX/GitX/DesignSystem/GlassContextMenu.swift`）。
  - 按钮、卡片、徽章统一复用 `GitX/GitX/DesignSystem/Theme.swift` 中的 `glassCard`、`HoverableListSurface`、`StatusBadgePill`、`GlassPillSegmentedControl`、`GlassPrimaryButtonStyle`、`GlassSecondaryButtonStyle`、`GlassDestructiveButtonStyle`、`GlassCircleIconButton`。
  - 必须同时适配浅色与深色模式，且遵循 `WorkspaceLayoutMetrics` 窄窗口布局约束（最小窗口宽度 `900pt` / `1020pt` 下不得出现左右溢出截断）。

---

## 4. 涉及文件清单

### 4.1 新增文件
1. `GitX/GitX/Models/GitWorktree.swift` — `GitWorktree` 模型、`WorktreeBranchMode` 枚举、路径规范化与推荐目录工具函数。
2. `GitX/GitX/Views/Sheets/WorktreeSheets.swift` — 包含：
   - `CreateWorktreeSheet`（新建工作树弹窗）
   - `RemoveWorktreeSheet`（移除工作树毛玻璃确认弹窗，支持 `--force` 与「同时删除对应分支」选项）
   - `LockWorktreeSheet`（锁定工作树毛玻璃弹窗，支持填写可选原因）

### 4.2 修改文件
1. `GitX/GitX/Models/Repository.swift` — `SavedRepository` 增加 `parentRepositoryId: UUID?` 与 `isLinkedWorktree` 计算属性（兼容旧 JSON）。
2. `GitX/GitX/Services/GitService.swift` — 增加 `resolveGitCommonDirectory(at:)`、`parseWorktreeListPorcelain(_:currentRepoPath:)`、全套 `worktree` 命令与 `worktreeQuickStatus(at:)`。
3. `GitX/GitX/Services/DirectoryWatcher.swift` — 支持传入可选 `gitCommonDirPath`，让 Linked Worktree 同时监听共享 `.git`（`refs/`、`packed-refs`、`worktrees/`）实现跨工作树实时刷新。
4. `GitX/GitX/State/AppStore.swift` — 增加 `topLevelRepositories`、`childWorktrees(for:)`、`openWorktree(_:parentRepo:inNewWindow:)`、`updateWorktreePath(from:to:)`、`removeLinkedWorktreeRecord(atPath:)`；调整 `iconPath(for:)`（子项自动继承主仓库图标）、`removeRepository(_:)`、`loadGlobalStats`、`fetchAllRepositories`、`filteredRepositories`。
5. `GitX/GitX/State/RepositoryWorkspaceModel.swift` — `BranchesSubTab` 新增 `.worktrees`；新增 `worktrees` 状态、sheet 控制状态、`worktreeByBranch` 映射及全部 Worktree 操作方法；接入 `loadInitial()`、`loadBranchesAndMeta(force:)`、`performExternalSync()`、`startWatchingIfNeeded()`。
6. `GitX/GitX/Views/Workspace/BranchesStashesView.swift` — 新增「工作树」子标签 UI（卡片列表、状态徽章、Prune 按钮、新建按钮、操作菜单）；在「本地分支」列表中标注被 Worktree 占用的分支并提供跳转入口。
7. `GitX/GitX/Views/Workspace/RepoRefDrawerView.swift` — 新增可折叠「工作树」区块；本地分支行显示 Worktree 占用提示，右键菜单增加「跳转到所在工作树」与「基于此分支新建工作树...」。
8. `GitX/GitX/Views/Workspace/RepositoryWorkspaceView.swift` — 挂载 3 个 Worktree Sheet；顶部标题栏对 Linked Worktree 展示 `Worktree` 跳转徽章。
9. `GitX/GitX/Views/Workspace/HistoryView.swift` — 提交行右键菜单新增「基于此提交新建工作树...」。
10. `GitX/GitX/Views/Sidebar/SidebarView.swift` — 基于 `store.topLevelRepositories` 渲染分组与置顶，并在主仓库下方渲染可折叠的 Linked Worktree 缩进子行。
11. `GitX/GitX/Views/Workspace/ActiveRepoTabBar.swift`、`GitX/GitX/Views/Dashboard/GlobalDashboardView.swift`、`GitX/GitX/Views/Sheets/QuickSwitcherOverlay.swift` — Tab 栏展示 Worktree 轻标识；Dashboard 统计改为 `topLevelRepositories`；QuickSwitcher 为子项展示 `Worktree` 徽章。
12. `GitX/GitXTests/GitXTests.swift` — 补充解析器单元测试、AppStore 方案 A 状态/统计去重测试与真实临时 Git 仓库端到端集成测试。

---

## 5. 数据模型与底层 Git 服务详细规格

### 5.1 `SavedRepository` 扩展（`GitX/GitX/Models/Repository.swift`）
- 新增属性：`var parentRepositoryId: UUID? = nil`
- 新增计算属性：`var isLinkedWorktree: Bool { parentRepositoryId != nil }`
- **向后兼容要求**：由于旧版持久化 `repositories.json` 中没有 `parentRepositoryId` 字段，`Codable` 解码必须使用 `decodeIfPresent(UUID.self, forKey: .parentRepositoryId)`（或保证 Swift 自动合成解码对可选类型不报错，建议补充旧 JSON 兼容解码单元测试）。

### 5.2 `GitWorktree` 模型（`GitX/GitX/Models/GitWorktree.swift`）
```swift
enum WorktreeBranchMode: Equatable, Sendable {
    /// git worktree add -b <newBranch> <path> [startPoint]
    case newBranch(name: String, startPoint: String?)
    /// git worktree add <path> <branch>  (or --track -b <local> <path> <remote>)
    case existingBranch(name: String, isRemote: Bool)
    /// git worktree add --detach <path> <commitOrRef>
    case detachedHead(startPoint: String)
}

struct GitWorktree: Identifiable, Hashable, Sendable {
    var id: String { path }            // standardizedFileURL.path
    let path: String
    let headHash: String               // 完整或短 hash（empty/0000 时为空串）
    let branch: String?                // refs/heads/ 前缀已剥离；detached 或 bare 时为 nil
    let isMain: Bool                   // porcelain 输出第一条恒为主工作树
    let isCurrent: Bool                // standardized(path) == standardized(currentRepoPath)
    let isDetached: Bool
    let isBare: Bool
    let isLocked: Bool
    let lockReason: String?
    let isPrunable: Bool
    let prunableReason: String?

    // 异步补全字段（列表首次渲染可先为空/0，不阻塞 UI）
    var dirtyCount: Int? = nil
    var aheadCount: Int = 0
    var behindCount: Int = 0
    var existsOnDisk: Bool = true

    var shortHash: String { String(headHash.prefix(7)) }
    var directoryName: String { (path as NSString).lastPathComponent }
    var abbreviatedPath: String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}
```
同时提供纯函数路径推导工具 `WorktreePathHelper`：
- `static func sanitizedBranchSlug(_ branchName: String) -> String`：将 `/`、空格、非法路径字符替换为 `-`，折叠连续 `-`，去除首尾 `-`。
- `static func suggestedPath(mainRepoPath: String, branchOrLabel: String) -> String`：返回主仓库父目录下 `<mainRepoDirName>-<slug>` 的标准化路径。

### 5.3 `GitService` 扩展（`GitX/GitX/Services/GitService.swift`）

1. **`resolveGitCommonDirectory(at path: String) -> String?`**：
   - 先调用 `resolveGitDirectory(at: path)` 得到 `gitDir`。
   - 检查 `gitDir/commondir` 文件是否存在：若存在，读取内容（去除空白），按相对 `gitDir`（或绝对路径）解析标准化路径并返回；若不存在，说明是普通主仓库，直接返回 `gitDir`。
2. **`parseWorktreeListPorcelain(_ raw: String, currentRepoPath: String) -> [GitWorktree]`**：
   - 必须解析 `git worktree list --porcelain -z` 的零字节（`\0`）输出格式！
   - 规则说明（`--porcelain -z` 规范）：
     - 每个属性以 `\0` 结尾，每条 worktree 记录之间以一个空 token（即连续 `\0\0`）分隔。
     - `worktree <path>`：开启新条目（注意路径中可能含空格或中文，`-z` 下无转义引号）。
     - `HEAD <sha>`：记录 `headHash`。
     - `branch refs/heads/<name>`：剥离 `refs/heads/` 存入 `branch`。
     - `detached`：`isDetached = true`。
     - `bare`：`isBare = true`。
     - `locked` 或 `locked <reason>`：`isLocked = true`，若有空格后文本则记录 `lockReason`。
     - `prunable` 或 `prunable <reason>`：`isPrunable = true`，若有空格后文本则记录 `prunableReason`。
     - 第一条记录 `isMain = true`，其余 `isMain = false`。
     - `isCurrent` 通过比对 `URL(fileURLWithPath: entryPath).standardizedFileURL.path == URL(fileURLWithPath: currentRepoPath).standardizedFileURL.path` 计算。
     - `existsOnDisk` 可在调用侧或 `FileManager.default.fileExists(atPath:)` 检查（单元测试中可传参控制或基于真实路径）。
3. **Git 命令方法**：
   - `worktrees(at path: String) async throws -> [GitWorktree]`：执行 `["worktree", "list", "--porcelain", "-z"]`，调用 `parseWorktreeListPorcelain`。
   - `worktreeQuickStatus(at path: String) async -> (dirtyCount: Int, ahead: Int, behind: Int)?`：先检查目录存在且 `isGitRepository(at: path)`，执行 `["status", "--porcelain=v2", "--branch", "-z"]`，复用 `parsePorcelainV2Status` 返回 `(parsed.changes.count, parsed.ahead, parsed.behind)`。
   - `addWorktree(at path: String, destinationPath: String, mode: WorktreeBranchMode) async throws`：
     - `.newBranch(let name, let startPoint)`：`["worktree", "add", "-b", name, destinationPath]` +（若 `startPoint` 非空则追加 `[startPoint]`）。
     - `.existingBranch(let name, let isRemote)`：
       - `isRemote == false`：`["worktree", "add", destinationPath, name]`。
       - `isRemote == true`：从 `origin/feat/x` 截取首个 `/` 后的本地名 `feat/x`（若本地分支尚不存在则用 `["worktree", "add", "--track", "-b", localName, destinationPath, name]`；若已存在则回退直接使用本地分支或报错提示）。
     - `.detachedHead(let startPoint)`：`["worktree", "add", "--detach", destinationPath, startPoint]`。
   - `removeWorktree(at path: String, worktreePath: String, force: Bool = false) async throws`：
     - `force ? ["worktree", "remove", "--force", worktreePath] : ["worktree", "remove", worktreePath]`。
   - `lockWorktree(at path: String, worktreePath: String, reason: String? = nil) async throws`：
     - 若 `reason` 去空白后非空：`["worktree", "lock", "--reason", trimmedReason, worktreePath]`，否则 `["worktree", "lock", worktreePath]`。
   - `unlockWorktree(at path: String, worktreePath: String) async throws`：`["worktree", "unlock", worktreePath]`。
   - `moveWorktree(at path: String, fromPath: String, toPath: String) async throws`：`["worktree", "move", fromPath, toPath]`。
   - `pruneWorktrees(at path: String) async throws`：`["worktree", "prune"]`。

### 5.4 `DirectoryWatcher` 跨工作树监听增强（`GitX/GitX/Services/DirectoryWatcher.swift`）
- `init` 增加可选参数 `gitCommonDirPath: String? = nil`。
- `startWatching(path:)` 中，若 `gitCommonDirPath` 非空且与 `standardizedRoot`、`gitDirPath` 均不重叠，则一并加入 `watchedPaths`。
- `classify(paths:gitDirPath:gitCommonDirPath:)` 同时识别来自 `gitDirPath`（本地 `HEAD`/`index`/`locked`）和 `gitCommonDirPath`（共享 `refs/`、`packed-refs`、`worktrees/`、`config`）的元数据变更事件。
- 在 `RepositoryWorkspaceModel.startWatchingIfNeeded()` 中同时传入 `GitService.resolveGitDirectory(at:)` 与 `GitService.resolveGitCommonDirectory(at:)`。

---

## 6. 状态管理与方案 A 生命周期规格

### 6.1 `AppStore`（`GitX/GitX/State/AppStore.swift`）
1. **顶层与子项视图计算**：
   - `var topLevelRepositories: [SavedRepository] { repositories.filter { $0.parentRepositoryId == nil } }`
   - `func childWorktrees(for parentId: UUID) -> [SavedRepository] { repositories.filter { $0.parentRepositoryId == parentId } }`
   - `filteredRepositories` 仅过滤 `topLevelRepositories`（供 `GlobalDashboardView` 使用）。
2. **全局统计与批量抓取去重**：
   - `loadGlobalStats` 传入 `topLevelRepositories`。
   - `fetchAllRepositories` 仅遍历 `topLevelRepositories` 中有效仓库；抓取完成后除刷新主仓库状态外，也刷新其已挂载 `childWorktrees` 的 `statusSummaries`。
3. **图标继承**：
   - `iconPath(for repo: SavedRepository) -> String?`：若 `repo.iconFileName == nil` 且 `let parentId = repo.parentRepositoryId`，则回退使用父仓库的 `iconPath(forRepoId: parentId)`。
4. **打开 Worktree**：
   - `func openWorktree(_ worktree: GitWorktree, from sourceRepo: SavedRepository, inNewWindow: Bool = false) async`
     - 标准化 `targetPath`。
     - **情况 1**：若 `repositories` 中已存在同路径记录 `existing`：
       - 若 `inNewWindow` 为 `true`，调用 `openNewWindow(with: existing.id)`；否则调用 `openRepository(existing.id)`。
     - **情况 2**：若 `worktree.isMain` 且路径尚未在 `repositories` 中：直接作为顶层仓库添加并打开。
     - **情况 3（核心方案 A）**：若为 Linked Worktree 且尚未登记：
       - 找到主仓库 `parentId = sourceRepo.parentRepositoryId ?? sourceRepo.id`（若存在则继承其 `groupId` 与 `accentIndex`）。
       - 生成显示名：`branch` 非空则用 `"\(parentRepo.name) · \(branch)"`，否则用 `worktree.directoryName`。
       - 创建 `SavedRepository(name: displayName, path: targetPath, groupId: parentRepo.groupId, accentIndex: parentRepo.accentIndex, parentRepositoryId: parentId)`，追加至 `repositories`，`saveCatalog()`，刷新其 `statusSummary`，然后按 `inNewWindow` 在新窗口或当前窗口新 Tab 打开。
5. **移动 Worktree 同步**：
   - `func updateWorktreePath(from oldPath: String, to newPath: String)`：若 `repositories` 中存在对应路径记录，更新其 `path`、停止并重建对应 `workspaceCache` 中的 watcher，保存目录。
6. **删除 Worktree / 删除主仓库联动**：
   - `func removeLinkedWorktreeRecord(atPath path: String, fallbackMainPath: String?)`：
     - 若有对应的 `SavedRepository`（且 `isLinkedWorktree`），先将其所有打开该 Tab 的窗口切换到主仓库（若存在 `fallbackMainPath` 对应仓库）或相邻 Tab，再从 `repositories`、`statusSummaries`、`workspaceCache`、持久化 `ChangeListState` 中彻底移除，不弹窗误导“本地文件保留”。
   - `removeRepository(_ repoId: UUID)`：
     - 若移除的是主仓库（`parentRepositoryId == nil`），一并清理其所有 `childWorktrees(for: repoId)` 的记录、Tab、watcher 与变更列表缓存。
     - 若移除的是 Linked Worktree 记录，绝不删除父仓库的图标文件（仅删除自身的 `iconFileName` 如单独设置过）。

### 6.2 `RepositoryWorkspaceModel`（`GitX/GitX/State/RepositoryWorkspaceModel.swift`）
1. **`BranchesSubTab` 扩展**：
   ```swift
   enum BranchesSubTab: String, CaseIterable, Identifiable, Sendable {
       case branches = "分支"
       case stashes = "贮藏"
       case tags = "标签"
       case worktrees = "工作树"
       case remotes = "远端"
   }
   ```
   对应英文标题：`"Worktrees"`。
2. **新增状态与计算属性**：
   - `var worktrees: [GitWorktree] = []`
   - `var showCreateWorktreeSheet: Bool = false`
   - `var worktreeStartPoint: String? = nil`
   - `var worktreePresetBranch: GitBranch? = nil`
   - `var pendingRemoveWorktree: GitWorktree? = nil`
   - `var pendingLockWorktree: GitWorktree? = nil`
   - `var currentWorktree: GitWorktree? { worktrees.first(where: \.isCurrent) }`
   - `var mainWorktree: GitWorktree? { worktrees.first(where: \.isMain) }`
   - `var isLinkedWorktree: Bool { currentWorktree.map { !$0.isMain } ?? repository.isLinkedWorktree }`
   - `var prunableWorktreesCount: Int { worktrees.filter(\.isPrunable).count }`
   - `var worktreeByBranch: [String: GitWorktree]`：将每个带 `branch` 的工作树映射到其 `GitWorktree`，用于分支列表 O(1) 查询是否被占用。
3. **加载与刷新时机**：
   - `loadInitial()`：与 `branches` 并行拉取 `GitService.worktrees(at:)`，随后异步补全每个非 `isPrunable` 工作树的 `dirtyCount / aheadCount / behindCount`（不阻塞首屏渲染）。
   - `loadBranchesAndMeta(force:)`：一并刷新 `worktrees` 并触发异步状态补全；这样 `refreshAll()`、`checkoutBranch`、`createBranch`、`deleteBranch`、`push`、`pull`、`fetch`、`performExternalSync` 都会自动保持 Worktree 列表最新。
4. **核心操作方法**：
   - `createWorktree(destinationPath: String, mode: WorktreeBranchMode, openAfterCreate: Bool) async`：
     - 调用 `GitService.addWorktree`，刷新 `loadBranchesAndMeta(force: true)` 与 `loadHistory`（如已加载）。
     - 若 `openAfterCreate == true`，从最新 `worktrees` 中找到对应条目并调用 `appStore?.openWorktree(...)`。
   - `removeWorktree(_ worktree: GitWorktree, force: Bool, deleteBranch: Bool) async`：
     - 防护：若 `worktree.isMain` 直接返回并 toast 提示「无法移除主工作树」。
     - 若 `worktree.isCurrent`：先通过主工作树路径执行 `git worktree remove`（不可在待删除目录本身作为 `cwd` 执行删除！必须以 `mainWorktree.path` 作为工作目录执行命令！），并先通知 `appStore?.removeLinkedWorktreeRecord(...)` 安全切回主仓库 Tab。
     - 若 `deleteBranch == true` 且 `let branch = worktree.branch`：移除成功后尝试 `GitService.deleteBranch(at: mainPath, name: branch, force: force)`，若因未合并失败则单独 toast 提示分支保留，不影响工作树移除结果。
   - `lockWorktree(_ worktree: GitWorktree, reason: String?) async` / `unlockWorktree(_ worktree: GitWorktree) async`
   - `moveWorktree(_ worktree: GitWorktree, to newPath: String) async`：
     - 执行 `GitService.moveWorktree`（若 `worktree.isCurrent`，同样以 `mainWorktree.path` 为 `cwd`），成功后调用 `appStore?.updateWorktreePath(from: worktree.path, to: newPath)` 并刷新。
   - `pruneWorktrees() async`：执行 `GitService.pruneWorktrees`，清理已失效工作树的 `AppStore` 子记录并刷新列表。

---

## 7. UI 界面详细规格

### 7.1 `BranchesStashesView` -> 「工作树」子标签
- 顶部操作栏：
  - 分段控件新增 `工作树 (N)`。
  - 当选中 `.worktrees` 时右侧显示：
    - `清理失效`（`GlassSecondaryButtonStyle`，图标 `sparkles` 或 `trash.slash`，当 `model.prunableWorktreesCount > 0` 时显示计数提示）。
    - `新建工作树`（`GlassPrimaryButtonStyle`，图标 `plus.rectangle.on.folder`）。
- 卡片列表（`ScrollView` + `glassCard` 容器 + `HoverableListSurface` 行）：
  - 主工作树置顶，其余按目录名排序。
  - 每行展示：
    - 左侧状态图标：主工作树（绿色 `house.fill` / `folder.fill`）、链接工作树（主题色 `rectangle.stack.fill`）、失效（橙色 `exclamationmark.triangle.fill`）。
    - 标题行：分支名（游离 HEAD 显示 `HEAD (<shortHash>)`，bare 显示 `Bare`）+ 徽章组合：
      - `主工作树`（`isMain`）
      - `当前`（`isCurrent`，绿色填充）
      - `已锁定`（`isLocked`，琥珀色 + `.help(lockReason ?? ...)`）
      - `目录已丢失`（`isPrunable`，红/橙色）
      - `N 处改动`（`dirtyCount > 0`，橙红）或 `干净`（`dirtyCount == 0`，浅绿）
      - `↑N` / `↓N`（若有领先/落后）
    - 副标题行：`abbreviatedPath`（等宽小字，中间省略）+ `shortHash`。
    - 右侧操作：
      - 非当前且未失效时：`打开` 按钮（`GlassSecondaryButtonStyle(size: .compact)`，点击在当前窗口 Tab 打开）。
      - 快捷图标按钮：在 Finder 显示（`folder`）、在终端打开（`terminal`）。
      - 更多菜单按钮（`ellipsis`，使用 `GlassContextMenu`）：在当前窗口打开、在新窗口打开、在 Finder 中显示、在终端中打开、复制路径、分隔线、锁定/解锁、移动目录...、分隔线、移除工作树...（非主工作树可用，红色危险样式）。
- **「本地分支」列表防冲突增强**：
  - 遍历 `model.localBranches` 时查询 `let occupied = model.worktreeByBranch[branch.name]`。
  - 若 `occupied != nil && !branch.isCurrent`：
    - 在分支名旁展示小徽章 `工作树`（图标 `rectangle.stack`，`.help(occupied.abbreviatedPath)`）。
    - 原来的 `切换` 按钮改为 `前往工作树`（点击直接调用 `store.openWorktree(occupied, from: model.repository)`），避免触发 `git checkout` 占用报错。
    - 分支右键/按钮增加「基于此新建工作树」。

### 7.2 `RepoRefDrawerView`（左侧分支栏）
- 在「本地分支」与「已贮藏」之间（或「标签」下方）新增 `drawerSection`：**`工作树`**（图标 `rectangle.stack`，tint `Color(hex: 0x0EA5E9)`，支持 `+` 快速打开 `CreateWorktreeSheet`）。
- 初始展开策略：`@State private var worktreesExpanded = false`，在 `.onChange(of: model.worktrees.count)` / `.onAppear` 当 `worktrees.count > 1` 时自动展开。
- 每行展示分支名/目录名、`当前` 绿点、锁定小图标、改动数小圆点；双击打开对应 Worktree；右键弹出 `GlassContextMenu`。
- 本地分支行若被其他 Worktree 占用，显示小工作树图标，右键菜单提供「跳转到工作树」与「基于此新建工作树...」。

### 7.3 `RepositoryWorkspaceView`（顶部标题栏）
- 当 `model.isLinkedWorktree` 为 `true` 时，在仓库名与分支胶囊之间显示轻量 `Worktree` 徽章（带 `rectangle.stack` 图标），点击弹出快捷操作（回到主工作树 / 管理所有工作树）。
- 挂载 3 个 Sheet：`showCreateWorktreeSheet`、`pendingRemoveWorktree`、`pendingLockWorktree`。

### 7.4 `SidebarView`（方案 A 主仓库下折叠子项）
- 所有顶层区块（置顶、分组、未分组）改用 `store.topLevelRepositories`。
- 新增 `@State private var expandedWorktreeParentIds: Set<UUID> = []`。
- 在渲染每个顶层仓库行 `repoRow(repo, indent:)` 时：
  - 若 `let children = store.childWorktrees(for: repo.id), !children.isEmpty`：
    - 在主仓库行右侧（或分支副标题旁）展示紧凑的 Worktree 折叠胶囊（如 `▸ 2` + `rectangle.stack` 图标），点击切换展开/折叠；
    - 当 `session.selectedDestination` 为其中某个子项，或搜索框 `store.searchText` 非空且命中子项时，自动展开显示子项；
    - 子项行缩进 `indent + 16`，采用更紧凑的高度与轻量分支图标，展示分支名、未推送 `↑N` 与未提交改动角标；右键支持「在新窗口打开」「在 Finder 显示」「在终端打开」「从侧边栏隐藏（不删除目录）」「移除工作树...」。

### 7.5 弹窗设计（`GitX/GitX/Views/Sheets/WorktreeSheets.swift`）
1. **`CreateWorktreeSheet`**：
   - 使用 `GlassSheetContainer(accentIndex: model.repository.accentIndex)`，宽约 `500pt`。
   - 顶部：`GlassPillSegmentedControl` 切换 3 种模式（新建分支 / 已有分支 / 游离 HEAD）。
   - 表单项：
     - 模式 1（新建分支）：新分支名输入框 + 基准分支/提交选择器（支持预填 `worktreeStartPoint`）。
     - 模式 2（已有分支）：本地/远端分支下拉列表（已被其他 Worktree 占用的本地分支标注「已占用」并禁用选择）。
     - 模式 3（游离 HEAD）：提交 Hash / Tag / 分支输入或选择。
     - 目标目录输入框（自动根据分支名实时联动更新，一旦用户手动修改则停止自动覆盖）+「浏览...」按钮（`NSOpenPanel` 选择目录）。
     - 开关：「创建后在 GitX 中打开」（默认 `true`）。
   - 实时校验区：目录已存在非空、分支名为空或已存在、路径与主仓库重叠时禁用主按钮并显示内联提示。
2. **`RemoveWorktreeSheet`**：
   - 使用 `GlassSheetContainer`，展示目标分支、路径、当前状态（是否有未提交改动、是否已锁定）。
   - 若存在未提交改动或已锁定：展示醒目警告条，提供「强制移除 (`--force`)」开关（未勾选且存在改动时说明需勾选强制移除）。
   - 若对应本地分支存在且非主分支/非游离 HEAD：提供「同时删除本地分支 `<branch>`」复选框（默认 `false`）。
   - 主操作按钮为 `GlassDestructiveButtonStyle(filled: true)`。
3. **`LockWorktreeSheet`**：
   - 轻量 `GlassSheetContainer`（宽约 `420pt`），可选输入锁定原因，确认调用 `lockWorktree`。

---

## 8. 关键边界条件与防踩坑清单

1. **删除或移动「当前正在查看的工作树」**：
   - 绝对不能以待删除/待移动目录本身作为 `GitRunner` 的 `cwd` 执行 `git worktree remove` 或 `git worktree move`（进程工作目录被移除会失败或导致状态异常）。必须统一通过 `mainWorktree.path` 执行管理命令。
2. **路径规范化与符号链接**：
   - macOS 下 `/var/...` 与 `/private/var/...` 在 `NSTemporaryDirectory()` 等场景下可能不一致，比对路径时优先使用 `URL(fileURLWithPath:).resolvingSymlinksInPath().standardizedFileURL.path`（或统一标准化），避免 `isCurrent` 误判。
3. **中文、空格与特殊字符路径**：
   - 必须使用 `git worktree list --porcelain -z`，禁止按换行分割不带 `-z` 的输出。
4. **分支占用冲突**：
   - 同一本地分支不能同时被两个 Worktree 检出；在 `CreateWorktreeSheet` 和分支列表中前置拦截并引导「前往工作树」。
5. **主仓库 `.git` 与 Linked Worktree 共享状态**：
   - 任一 Worktree 提交/推送/建分支后，通过 `DirectoryWatcher` 监听 `gitCommonDir` 自动触发另一窗口/标签页的 `performExternalSync`，保持提交历史与分支状态实时一致。
6. **异步状态加载防竞态**：
   - `worktreeQuickStatus` 异步补全返回后，需按 `path` 合并写回当前 `worktrees` 数组，若期间列表已被刷新替换则安全跳过已不存在的项。

---

## 9. 分阶段实施路线（AI 开发执行顺序）

### 阶段 1：数据模型、Git 服务层与文件监听
- 修改 `Repository.swift`（`parentRepositoryId` + Codable 向后兼容）。
- 新建 `GitWorktree.swift`（模型 + `WorktreePathHelper`）。
- 修改 `GitService.swift`（`resolveGitCommonDirectory`、`parseWorktreeListPorcelain`、全套 worktree 命令、`worktreeQuickStatus`）。
- 修改 `DirectoryWatcher.swift`（支持 `gitCommonDirPath` 监听）。
- 运行单测验证解析器与命令层。

### 阶段 2：AppStore（方案 A）与 WorkspaceModel 状态层
- 修改 `AppStore.swift`（`topLevelRepositories`、`childWorktrees`、`openWorktree`、`updateWorktreePath`、`removeLinkedWorktreeRecord`、图标继承、统计与批量抓取去重）。
- 修改 `RepositoryWorkspaceModel.swift`（`BranchesSubTab.worktrees`、`worktrees` 状态加载与异步补全、`worktreeByBranch`、全部操作方法、`startWatchingIfNeeded` 传入 `gitCommonDirPath`）。

### 阶段 3：UI 组件、弹窗与联动入口
- 新建 `WorktreeSheets.swift`（`CreateWorktreeSheet`、`RemoveWorktreeSheet`、`LockWorktreeSheet`）。
- 修改 `BranchesStashesView.swift`（工作树子标签页 + 本地分支占用提示）。
- 修改 `RepoRefDrawerView.swift`（工作树折叠分组 + 分支右键联动）。
- 修改 `RepositoryWorkspaceView.swift`（挂载 Sheet + 顶部 Linked Worktree 徽章）。
- 修改 `HistoryView.swift`（提交右键「基于此提交新建工作树...」）。
- 修改 `SidebarView.swift`（主仓库下折叠子项渲染与搜索展开）。
- 修改 `ActiveRepoTabBar.swift`、`GlobalDashboardView.swift`、`QuickSwitcherOverlay.swift`。

### 阶段 4：单元测试、集成测试与验收
- 在 `GitX/GitXTests/GitXTests.swift` 新增以下测试套件：
  1. `GitWorktreeParserTests`：
     - 解析主工作树 + 常规分支 + 游离 HEAD + bare + 中文/空格路径；
     - 解析 `locked`（带原因 / 不带原因）与 `prunable`（带原因 / 不带原因）；
     - 验证 `WorktreePathHelper.suggestedPath` 对斜杠和特殊字符的处理。
  2. `AppStoreWorktreeHierarchyTests`（`@MainActor`）：
     - 验证旧版不含 `parentRepositoryId` 的 JSON 正常解码；
     - 验证方案 A 下 `topLevelRepositories` 与 `childWorktrees(for:)` 正确分离；
     - 验证删除主仓库级联清理子 Worktree 记录与打开的 Tab；
     - 验证 `updateWorktreePath` 与 `removeLinkedWorktreeRecord` 的 Tab 切回逻辑。
  3. `GitWorktreeIntegrationTests`（`@MainActor`）：
     - 在临时目录创建真实 Git 仓库，端到端执行 `addWorktree`（新建分支、游离 HEAD）-> `worktrees(at:)` -> 脏工作区 `worktreeQuickStatus` -> `lockWorktree` / `unlockWorktree` -> `moveWorktree` -> 手动删除目录触发 `prunable` -> `pruneWorktrees` -> `removeWorktree`（含 `--force` 与同步删分支）；
     - 验证 `resolveGitCommonDirectory(at:)` 对主仓库和 Linked Worktree 均返回主仓库 `.git` 路径。

---

## 10. 验收命令与完成标准

执行单元测试（**注意仅执行 `GitXTests`，不要运行 `GitXUITests`，避免与本机运行中的 `GitX.app` 冲突**）：

```bash
xcodebuild -project GitX/GitX.xcodeproj -scheme GitX -destination 'platform=macOS' -only-testing:GitXTests test
```

### 验收清单
- [ ] `xcodebuild ... -only-testing:GitXTests test` 全部通过（`** TEST SUCCEEDED **`），零编译错误。
- [ ] 浅色模式与深色模式下，工作树列表、新建/移除/锁定弹窗、侧边栏折叠子项视觉风格与现有毛玻璃设计一致。
- [ ] 窗口缩窄至 `900pt` / `1020pt` 且同时展开侧边栏与分支栏时，工作树页面与分支栏无左右溢出遮挡。
- [ ] 中英文语言切换后，全部新增文案、按钮、提示、Toast 均正确切换。
- [ ] 打开多个 Worktree 后，侧边栏主分组计数、全局总览卡片数、全局统计提交数均无重复统计。
