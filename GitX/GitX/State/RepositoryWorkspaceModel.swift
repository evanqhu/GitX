import AppKit
import Foundation
import Observation

enum WorkspaceTab: String, CaseIterable, Identifiable, Sendable {
    case changes = "文件状态"
    case history = "提交历史"
    case branches = "分支贮藏"
    case stats = "仓库统计"

    var id: String { rawValue }

    func title(in lang: AppLanguage) -> String {
        switch self {
        case .changes: return lang.t("文件状态", "Changes")
        case .history: return lang.t("提交历史", "History")
        case .branches: return lang.t("分支贮藏", "Branches")
        case .stats: return lang.t("仓库统计", "Stats")
        }
    }

    var icon: String {
        switch self {
        case .changes: return "doc.badge.plus"
        case .history: return "clock.arrow.circlepath"
        case .branches: return "arrow.triangle.branch"
        case .stats: return "chart.bar.xaxis"
        }
    }
}

enum BranchesSubTab: String, CaseIterable, Identifiable, Sendable {
    case branches = "分支"
    case stashes = "贮藏"
    case tags = "标签"
    case remotes = "远端"

    var id: String { rawValue }

    func title(in lang: AppLanguage) -> String {
        switch self {
        case .branches: return lang.t("分支", "Branches")
        case .stashes: return lang.t("贮藏", "Stashes")
        case .tags: return lang.t("标签", "Tags")
        case .remotes: return lang.t("远端", "Remotes")
        }
    }
}

struct FlatFileTreeRow: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let depth: Int
    let isDirectory: Bool
    let change: GitFileChange?

    static func flatten(changes: [GitFileChange], staged: Bool) -> [FlatFileTreeRow] {
        let tree = FileTreeNode.buildTree(from: changes, staged: staged)
        var result: [FlatFileTreeRow] = []
        result.reserveCapacity(changes.count + 8)

        func walk(_ nodes: [FileTreeNode], depth: Int) {
            for node in nodes {
                result.append(FlatFileTreeRow(
                    id: node.id,
                    name: node.name,
                    depth: depth,
                    isDirectory: node.isDirectory,
                    change: node.change
                ))
                if !node.children.isEmpty {
                    walk(node.children, depth: depth + 1)
                }
            }
        }
        walk(tree, depth: 0)
        return result
    }
}

@Observable
@MainActor
final class RepositoryWorkspaceModel {
    var repository: SavedRepository

    var selectedTab: WorkspaceTab = .history
    var branchesSubTab: BranchesSubTab = .branches
    var statusSummary: RepositoryStatusSummary = .init()
    var isBusy: Bool = false
    var busyMessage: String = ""
    var errorMessage: String?

    // Changes & Diff (cached derived lists so typing in composer doesn't re-filter or rebuild trees)
    var changes: [GitFileChange] = [] {
        didSet { rebuildFilteredFileLists() }
    }
    var fileFilterText: String = "" {
        didSet { rebuildFilteredFileLists() }
    }
    var useTreeView: Bool = false {
        didSet { rebuildTreeLists() }
    }
    private(set) var stagedFiles: [GitFileChange] = []
    private(set) var unstagedFiles: [GitFileChange] = []
    private(set) var stagedTreeRows: [FlatFileTreeRow] = []
    private(set) var unstagedTreeRows: [FlatFileTreeRow] = []
    private(set) var hasStagedChanges: Bool = false

    var selectedFile: GitFileChange?
    var selectedFileIsStaged: Bool = false
    var activeDiffFiles: [DiffFile] = []
    var isLoadingDiff: Bool = false

    // Commit Composer
    var commitSummary: String = ""
    var commitBody: String = ""
    var isAmend: Bool = false
    var pushAfterCommit: Bool = false
    var isGeneratingAI: Bool = false

    // History & Graph
    var commits: [GitCommit] = []
    var graphRows: [CommitGraphRow] = []
    var maxLanesOverall: Int = 2
    private var commitRelativeDates: [String: String] = [:]
    private var commitRelativeDatesLanguage: AppLanguage = L10n.current
    var historyAllBranches: Bool = true
    var historyIncludeRemotes: Bool = true
    var historyTopoOrder: Bool = true
    var historySearchQuery: String = ""
    var isSelectingUncommittedInHistory: Bool = false
    var selectedCommit: GitCommit?
    var selectedCommitFiles: [CommitFileStat] = []
    var selectedCommitFilePath: String?
    var selectedCommitDiffFiles: [DiffFile] = []
    var isLoadingHistory: Bool = false
    var hasMoreCommits: Bool = true
    private var historyLoadedOnce: Bool = false
    private var hasLoadedInitial: Bool = false

    // Branches / Stashes / Tags / Remotes
    var branches: [GitBranch] = []
    var tags: [GitTag] = []
    var stashes: [GitStash] = []
    var remotes: [GitRemote] = []
    var selectedStash: GitStash?
    var selectedStashDiffFiles: [DiffFile] = []
    private var metaLoadedOnce: Bool = false

    // Single-repo Stats
    var repoStats: StatsSnapshot?
    var isLoadingStats: Bool = false

    // Sheets
    var showCreateBranchSheet: Bool = false
    var branchStartPoint: String?
    var showSaveStashSheet: Bool = false
    var showCreateTagSheet: Bool = false
    var tagTargetHash: String?
    var showRepoSettingsSheet: Bool = false

    private var watcher: DirectoryWatcher?
    private weak var appStore: AppStore?
    private var diffLoadTask: Task<Void, Never>?
    private var commitSelectTask: Task<Void, Never>?
    private var commitFileDiffTask: Task<Void, Never>?
    private var lastKnownRefsFingerprint: String?
    private var lastAutoSyncAt: Date = .distantPast
    private var pendingWatcherKinds: DirectoryChangeKind = []
    private var isAutoSyncing: Bool = false

    init(repository: SavedRepository, appStore: AppStore) {
        self.repository = repository
        self.appStore = appStore
        if let existing = appStore.statusSummaries[repository.id] {
            self.statusSummary = existing
        }
    }

    func startWatchingIfNeeded() {
        guard appStore?.settings.autoRefreshEnabled == true else { return }
        guard watcher == nil, GitService.isGitRepository(at: repository.path) else { return }
        let gitDirPath = GitService.resolveGitDirectory(at: repository.path)
        watcher = DirectoryWatcher(path: repository.path, gitDirPath: gitDirPath) { [weak self] kinds in
            Task { @MainActor [weak self] in
                await self?.handleWatcherEvent(kinds)
            }
        }
    }

    private func handleWatcherEvent(_ kinds: DirectoryChangeKind) async {
        pendingWatcherKinds.formUnion(kinds)
        guard !isBusy, !isAutoSyncing else { return }
        await drainPendingWatcherEvents()
    }

    private func drainPendingWatcherEvents() async {
        guard !isBusy, !isAutoSyncing, !pendingWatcherKinds.isEmpty else { return }
        isAutoSyncing = true
        defer { isAutoSyncing = false }

        while !pendingWatcherKinds.isEmpty && !isBusy {
            let kinds = pendingWatcherKinds
            pendingWatcherKinds = []
            await performExternalSync(includeGitMetadata: kinds.contains(.gitMetadata))
        }
    }

    /// Lightweight freshness check used when returning to the app or switching back to an open tab.
    func syncIfStale(force: Bool = false, cooldown: TimeInterval = 1.5) async {
        guard hasLoadedInitial, !isBusy, !isAutoSyncing else { return }
        if !force && Date().timeIntervalSince(lastAutoSyncAt) < cooldown {
            return
        }
        isAutoSyncing = true
        defer { isAutoSyncing = false }

        await performExternalSync(includeGitMetadata: true)

        if selectedTab == .history && !commits.isEmpty {
            rebuildLocalizedRelativeDates(for: L10n.current)
        }

        if !pendingWatcherKinds.isEmpty && !isBusy {
            let remaining = pendingWatcherKinds
            pendingWatcherKinds = []
            await performExternalSync(includeGitMetadata: remaining.contains(.gitMetadata))
        }
    }

    private func performExternalSync(includeGitMetadata: Bool) async {
        lastAutoSyncAt = Date()
        await refreshStatusAndChanges()
        guard !statusSummary.isMissing else { return }

        let headChanged = statusSummary.lastCommitHash != nil && statusSummary.lastCommitHash != commits.first?.hash
        guard includeGitMetadata || headChanged else { return }

        let newFingerprint = await GitService.refsFingerprint(
            at: repository.path,
            currentBranch: statusSummary.currentBranch
        )
        guard newFingerprint != lastKnownRefsFingerprint else { return }
        lastKnownRefsFingerprint = newFingerprint

        if historyLoadedOnce || selectedTab == .history {
            await loadHistory(reset: true, preserveSelection: true)
        }
        await loadBranchesAndMeta(force: true)
    }

    func stopWatching() {
        watcher?.stop()
        watcher = nil
        pendingWatcherKinds = []
        diffLoadTask?.cancel()
        commitSelectTask?.cancel()
        commitFileDiffTask?.cancel()
    }

    // MARK: - Cached Derived Lists

    private func rebuildFilteredFileLists() {
        let query = fileFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let stagedRaw = changes.filter { $0.isStaged && !$0.isConflicted }
        let unstagedRaw = changes.filter { $0.isUnstaged || $0.isUntracked || $0.isConflicted }

        hasStagedChanges = !stagedRaw.isEmpty
        if query.isEmpty {
            stagedFiles = stagedRaw
            unstagedFiles = unstagedRaw
        } else {
            stagedFiles = stagedRaw.filter { $0.path.lowercased().contains(query) }
            unstagedFiles = unstagedRaw.filter { $0.path.lowercased().contains(query) }
        }
        if useTreeView {
            rebuildTreeLists()
        }
    }

    private func rebuildTreeLists() {
        guard useTreeView else {
            stagedTreeRows = []
            unstagedTreeRows = []
            return
        }
        stagedTreeRows = FlatFileTreeRow.flatten(changes: stagedFiles, staged: true)
        unstagedTreeRows = FlatFileTreeRow.flatten(changes: unstagedFiles, staged: false)
    }

    func relativeDate(for commit: GitCommit) -> String {
        let lang = L10n.current
        if commitRelativeDatesLanguage == lang, let cached = commitRelativeDates[commit.hash] {
            return cached
        }
        return DateDisplay.relativeString(from: commit.authorDate, language: lang)
    }

    func rebuildLocalizedRelativeDates(for language: AppLanguage) {
        let now = Date()
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.unitsStyle = .short
        var dates: [String: String] = [:]
        dates.reserveCapacity(commits.count)
        for commit in commits {
            dates[commit.hash] = formatter.localizedString(for: commit.authorDate, relativeTo: now)
        }
        commitRelativeDates = dates
        commitRelativeDatesLanguage = language
    }

    var localBranches: [GitBranch] { branches.filter { !$0.isRemote } }
    var remoteBranches: [GitBranch] { branches.filter { $0.isRemote } }

    var canCommit: Bool {
        let hasMessage = !commitSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isAmend { return hasMessage && !isBusy }
        return hasMessage && hasStagedChanges && !isBusy
    }

    // MARK: - Loading & Refresh

    /// Loads once for a cached workspace instance; subsequent tab switches trigger a lightweight freshness check.
    func loadInitialIfNeeded() async {
        if hasLoadedInitial {
            startWatchingIfNeeded()
            if appStore?.settings.autoRefreshEnabled == true {
                Task { [weak self] in
                    await self?.syncIfStale()
                }
            }
            return
        }
        await loadInitial()
    }

    /// Default tab is Commit History, so load status/changes, branches, and history concurrently.
    func loadInitial() async {
        hasLoadedInitial = true
        async let statusTask: Void = refreshStatusAndChanges()
        async let branchesTask = GitService.branches(at: repository.path)
        async let historyTask: Void = loadHistoryIfNeeded()
        _ = await (statusTask, historyTask)
        if let fetchedBranches = try? await branchesTask {
            branches = fetchedBranches
        }
        lastKnownRefsFingerprint = await GitService.refsFingerprint(
            at: repository.path,
            currentBranch: statusSummary.currentBranch
        )
        lastAutoSyncAt = Date()
        startWatchingIfNeeded()
        Task { [weak self] in
            await self?.loadRefDrawerMeta()
        }
    }

    private func loadRefDrawerMeta() async {
        async let t = GitService.tags(at: repository.path)
        async let s = GitService.stashes(at: repository.path)
        tags = (try? await t) ?? []
        stashes = (try? await s) ?? []
    }

    func refreshAll() async {
        await refreshStatusAndChanges()
        switch selectedTab {
        case .changes:
            if let file = selectedFile {
                await loadDiff(for: file, staged: selectedFileIsStaged)
            }
        case .history:
            await loadHistory(reset: true)
        case .branches:
            await loadBranchesAndMeta(force: true)
        case .stats:
            await loadStats(force: true)
        }
        if !statusSummary.isMissing {
            lastKnownRefsFingerprint = await GitService.refsFingerprint(
                at: repository.path,
                currentBranch: statusSummary.currentBranch
            )
        }
        lastAutoSyncAt = Date()
    }

    func refreshStatusAndChanges() async {
        let path = repository.path
        guard GitService.isGitRepository(at: path) else {
            statusSummary = .missing
            appStore?.statusSummaries[repository.id] = .missing
            return
        }

        let snapshot = await GitService.workspaceSnapshot(at: path)
        statusSummary = snapshot.summary
        appStore?.statusSummaries[repository.id] = snapshot.summary
        changes = snapshot.changes

        if let sel = selectedFile {
            let stillExists = snapshot.changes.first {
                $0.path == sel.path && (selectedFileIsStaged ? $0.isStaged : ($0.isUnstaged || $0.isUntracked || $0.isConflicted))
            }
            if let updated = stillExists {
                selectedFile = updated
                diffLoadTask?.cancel()
                diffLoadTask = Task { [weak self] in
                    await self?.loadDiff(for: updated, staged: self?.selectedFileIsStaged ?? false)
                }
            } else {
                autoSelectFirstFile()
            }
        } else {
            autoSelectFirstFile()
        }
    }

    private func autoSelectFirstFile() {
        if let firstUnstaged = unstagedFiles.first {
            selectFile(firstUnstaged, staged: false)
        } else if let firstStaged = stagedFiles.first {
            selectFile(firstStaged, staged: true)
        } else {
            selectedFile = nil
            activeDiffFiles = []
        }
    }

    func selectFile(_ file: GitFileChange, staged: Bool) {
        selectedFile = file
        selectedFileIsStaged = staged
        diffLoadTask?.cancel()
        diffLoadTask = Task { [weak self] in
            await self?.loadDiff(for: file, staged: staged)
        }
    }

    private func loadDiff(for file: GitFileChange, staged: Bool) async {
        isLoadingDiff = true
        defer { isLoadingDiff = false }
        do {
            let files = try await GitService.diff(at: repository.path, file: file, staged: staged)
            guard !Task.isCancelled else { return }
            activeDiffFiles = files
        } catch {
            guard !Task.isCancelled else { return }
            activeDiffFiles = []
        }
    }

    // MARK: - Staging & Hunk Actions

    func performAction(_ label: String, operation: @escaping () async throws -> Void) async {
        isBusy = true
        busyMessage = label
        errorMessage = nil
        defer {
            isBusy = false
            busyMessage = ""
            if !pendingWatcherKinds.isEmpty {
                Task { [weak self] in
                    await self?.drainPendingWatcherEvents()
                }
            }
        }
        do {
            try await operation()
            await refreshStatusAndChanges()
            if !statusSummary.isMissing {
                lastKnownRefsFingerprint = await GitService.refsFingerprint(
                    at: repository.path,
                    currentBranch: statusSummary.currentBranch
                )
            }
            lastAutoSyncAt = Date()
            appStore?.showToast(L10n.t("\(label)完成", "\(label) completed"))
        } catch {
            errorMessage = error.localizedDescription
            appStore?.showToast(error.localizedDescription, isError: true)
        }
    }

    func stageFile(_ file: GitFileChange) async {
        do {
            try await GitService.stageFile(at: repository.path, filePath: file.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast(L10n.t("暂存失败：\(error.localizedDescription)", "Stage failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func unstageFile(_ file: GitFileChange) async {
        do {
            try await GitService.unstageFile(at: repository.path, filePath: file.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast(L10n.t("取消暂存失败：\(error.localizedDescription)", "Unstage failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func stageAll() async {
        do {
            try await GitService.stageAll(at: repository.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast(L10n.t("全部暂存失败：\(error.localizedDescription)", "Stage all failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func unstageAll() async {
        do {
            try await GitService.unstageAll(at: repository.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast(L10n.t("取消全部暂存失败：\(error.localizedDescription)", "Unstage all failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func discardFile(_ file: GitFileChange) async {
        do {
            try await GitService.discardFile(at: repository.path, file: file)
            await refreshStatusAndChanges()
            appStore?.showToast(L10n.t("已丢弃 \(file.fileName) 的改动", "Discarded changes in \(file.fileName)"))
        } catch {
            appStore?.showToast(L10n.t("丢弃失败：\(error.localizedDescription)", "Discard failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func stageHunk(file: DiffFile, hunk: DiffHunk) async {
        do {
            try await GitService.stageHunk(at: repository.path, filePath: file.newPath, oldPath: file.oldPath, hunk: hunk)
            await refreshStatusAndChanges()
            appStore?.showToast(L10n.t("已暂存该代码块", "Staged hunk"))
        } catch {
            appStore?.showToast(L10n.t("暂存代码块失败：\(error.localizedDescription)", "Stage hunk failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func unstageHunk(file: DiffFile, hunk: DiffHunk) async {
        do {
            try await GitService.unstageHunk(at: repository.path, filePath: file.newPath, oldPath: file.oldPath, hunk: hunk)
            await refreshStatusAndChanges()
            appStore?.showToast(L10n.t("已取消暂存该代码块", "Unstaged hunk"))
        } catch {
            appStore?.showToast(L10n.t("取消暂存失败：\(error.localizedDescription)", "Unstage hunk failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func discardHunk(file: DiffFile, hunk: DiffHunk) async {
        do {
            try await GitService.discardHunk(at: repository.path, filePath: file.newPath, oldPath: file.oldPath, hunk: hunk)
            await refreshStatusAndChanges()
            appStore?.showToast(L10n.t("已回滚该代码块", "Discarded hunk"))
        } catch {
            appStore?.showToast(L10n.t("回滚代码块失败：\(error.localizedDescription)", "Discard hunk failed: \(error.localizedDescription)"), isError: true)
        }
    }

    // MARK: - Commit & AI

    func toggleAmend(_ enabled: Bool) async {
        isAmend = enabled
        if enabled && commitSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let last = await GitService.lastCommitMessage(at: repository.path)
            commitSummary = last.subject
            commitBody = last.body
        }
    }

    func submitCommit() async {
        guard canCommit else { return }
        let summary = commitSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = commitBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullMessage = body.isEmpty ? summary : "\(summary)\n\n\(body)"

        let shouldPush = pushAfterCommit
        let amend = isAmend
        isBusy = true
        busyMessage = amend ? L10n.t("正在修补提交...", "Amending commit...") : L10n.t("正在提交...", "Committing...")
        errorMessage = nil
        defer {
            isBusy = false
            busyMessage = ""
            if !pendingWatcherKinds.isEmpty {
                Task { [weak self] in
                    await self?.drainPendingWatcherEvents()
                }
            }
        }

        do {
            try await GitService.commit(at: repository.path, message: fullMessage, amend: amend)
            commitSummary = ""
            commitBody = ""
            isAmend = false
            if shouldPush {
                busyMessage = L10n.t("正在推送...", "Pushing...")
                try await GitService.push(at: repository.path)
                appStore?.showToast(L10n.t("已提交并推送到远端", "Committed and pushed to remote"))
            } else {
                appStore?.showToast(L10n.t("提交成功", "Commit succeeded"))
            }
            await refreshStatusAndChanges()
            if historyLoadedOnce {
                await loadHistory(reset: true)
            }
            if !statusSummary.isMissing {
                lastKnownRefsFingerprint = await GitService.refsFingerprint(
                    at: repository.path,
                    currentBranch: statusSummary.currentBranch
                )
            }
            lastAutoSyncAt = Date()
            Task { await appStore?.loadGlobalStats(force: true) }
        } catch {
            errorMessage = error.localizedDescription
            appStore?.showToast(error.localizedDescription, isError: true)
        }
    }

    func generateCommitMessageWithAI() async {
        guard let config = appStore?.settings.aiConfig else { return }
        isGeneratingAI = true
        defer { isGeneratingAI = false }
        do {
            let diff = try await GitService.stagedDiffRaw(at: repository.path)
            let generated = try await AICommitService.generateCommitMessage(diff: diff, config: config)
            let lines = generated.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            commitSummary = lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? generated
            if lines.count > 1 {
                commitBody = lines[1].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            appStore?.showToast(L10n.t("AI 已生成提交信息", "AI generated commit message"))
        } catch {
            appStore?.showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Sync Actions

    func pull(rebase: Bool = false) async {
        await performAction(rebase ? "Pull (Rebase)" : L10n.t("拉取", "Pull")) {
            try await GitService.pull(at: self.repository.path, rebase: rebase)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
            if self.metaLoadedOnce { await self.loadBranchesAndMeta(force: true) }
        }
    }

    func push(tags: Bool = false, forceWithLease: Bool = false) async {
        await performAction(forceWithLease ? L10n.t("强推 (with-lease)", "Force push (with-lease)") : L10n.t("推送", "Push")) {
            try await GitService.push(at: self.repository.path, tags: tags, forceWithLease: forceWithLease)
            if self.metaLoadedOnce { await self.loadBranchesAndMeta(force: true) }
        }
    }

    func fetch(prune: Bool = true) async {
        await performAction(L10n.t("抓取远端", "Fetch")) {
            try await GitService.fetch(at: self.repository.path, prune: prune)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
            if self.metaLoadedOnce { await self.loadBranchesAndMeta(force: true) }
        }
    }

    // MARK: - History

    func loadHistoryIfNeeded() async {
        if !historyLoadedOnce {
            await loadHistory(reset: true)
        }
    }

    func loadHistory(reset: Bool = false, preserveSelection: Bool = false) async {
        if isLoadingHistory { return }
        isLoadingHistory = true
        defer { isLoadingHistory = false }

        let previousCommitHash = reset ? selectedCommit?.hash : nil
        let wasSelectingUncommitted = reset && isSelectingUncommittedInHistory

        let skip = reset ? 0 : commits.count
        let pageSize = 200
        do {
            let fetched = try await GitService.commitLog(
                at: repository.path,
                allBranches: historyAllBranches,
                includeRemotes: historyIncludeRemotes,
                topoOrder: historyTopoOrder,
                searchQuery: historySearchQuery,
                limit: pageSize,
                skip: skip
            )
            let updatedCommits: [GitCommit]
            if reset {
                updatedCommits = fetched
            } else {
                let existing = Set(commits.map(\.hash))
                updatedCommits = commits + fetched.filter { !existing.contains($0.hash) }
            }

            // Build graph layout and relative dates off the main thread.
            let lang = L10n.current
            let computed = await Task.detached(priority: .userInitiated) { () -> ([CommitGraphRow], Int, [String: String]) in
                let rows = CommitGraphLayout.build(commits: updatedCommits)
                let maxLanes = min(8, max(2, rows.map(\.maxLaneCount).max() ?? 2))
                let now = Date()
                let formatter = RelativeDateTimeFormatter()
                formatter.locale = lang.locale
                formatter.unitsStyle = .short
                var dates: [String: String] = [:]
                dates.reserveCapacity(updatedCommits.count)
                for commit in updatedCommits {
                    dates[commit.hash] = formatter.localizedString(for: commit.authorDate, relativeTo: now)
                }
                return (rows, maxLanes, dates)
            }.value

            commits = updatedCommits
            graphRows = computed.0
            maxLanesOverall = computed.1
            commitRelativeDates = computed.2
            commitRelativeDatesLanguage = lang
            hasMoreCommits = fetched.count == pageSize
            historyLoadedOnce = true

            if reset {
                if preserveSelection {
                    if wasSelectingUncommitted && !changes.isEmpty {
                        selectUncommittedInHistory()
                    } else if let previousCommitHash,
                              let matching = commits.first(where: { $0.hash == previousCommitHash }) {
                        // Refresh commit metadata (e.g. moved branch/tag badges) without disrupting files/diff pane.
                        isSelectingUncommittedInHistory = false
                        selectedCommit = matching
                        if selectedCommitFiles.isEmpty {
                            selectCommit(matching)
                        }
                    } else if let first = commits.first {
                        selectCommit(first)
                    } else {
                        isSelectingUncommittedInHistory = false
                        selectedCommit = nil
                        selectedCommitFiles = []
                        selectedCommitDiffFiles = []
                    }
                } else if !changes.isEmpty && wasSelectingUncommitted {
                    selectUncommittedInHistory()
                } else if let first = commits.first {
                    selectCommit(first)
                } else {
                    isSelectingUncommittedInHistory = false
                    selectedCommit = nil
                    selectedCommitFiles = []
                    selectedCommitDiffFiles = []
                }
            }
        } catch {
            appStore?.showToast(L10n.t("加载历史失败：\(error.localizedDescription)", "Failed to load history: \(error.localizedDescription)"), isError: true)
        }
    }

    func selectUncommittedInHistory() {
        isSelectingUncommittedInHistory = true
        selectedCommit = nil
        commitSelectTask?.cancel()
        commitFileDiffTask?.cancel()
        if selectedFile == nil {
            autoSelectFirstFile()
        }
    }

    func selectCommit(_ commit: GitCommit) {
        isSelectingUncommittedInHistory = false
        selectedCommit = commit
        selectedCommitFilePath = nil
        selectedCommitDiffFiles = []
        commitSelectTask?.cancel()
        commitFileDiffTask?.cancel()
        commitSelectTask = Task { [weak self] in
            guard let self else { return }
            do {
                let files = try await GitService.commitFiles(at: self.repository.path, hash: commit.hash)
                guard !Task.isCancelled else { return }
                self.selectedCommitFiles = files
                if let first = files.first {
                    self.selectCommitFile(first.path)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.selectedCommitFiles = []
            }
        }
    }

    func selectCommitFile(_ filePath: String) {
        guard let commit = selectedCommit else { return }
        selectedCommitFilePath = filePath
        commitFileDiffTask?.cancel()
        commitFileDiffTask = Task { [weak self] in
            guard let self else { return }
            do {
                let diff = try await GitService.commitFileDiff(
                    at: self.repository.path,
                    hash: commit.hash,
                    filePath: filePath
                )
                guard !Task.isCancelled else { return }
                self.selectedCommitDiffFiles = diff
            } catch {
                guard !Task.isCancelled else { return }
                self.selectedCommitDiffFiles = []
            }
        }
    }

    func cherryPick(_ hash: String) async {
        await performAction("Cherry-pick") {
            try await GitService.cherryPick(at: self.repository.path, hash: hash)
            await self.loadHistory(reset: true)
        }
    }

    func revertCommit(_ hash: String) async {
        await performAction("Revert") {
            try await GitService.revertCommit(at: self.repository.path, hash: hash)
            await self.loadHistory(reset: true)
        }
    }

    func resetToCommit(_ hash: String, mode: String) async {
        await performAction("Reset (\(mode))") {
            try await GitService.resetToCommit(at: self.repository.path, hash: hash, mode: mode)
            await self.loadHistory(reset: true)
        }
    }

    func copyToClipboard(_ text: String, label: String = L10n.t("已复制", "Copied")) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        appStore?.showToast(label)
    }

    // MARK: - Branches, Stashes, Tags, Remotes

    func loadBranchesAndMeta(force: Bool = false) async {
        if metaLoadedOnce && !force { return }
        async let b = GitService.branches(at: repository.path)
        async let t = GitService.tags(at: repository.path)
        async let s = GitService.stashes(at: repository.path)
        async let r = GitService.remotes(at: repository.path)

        branches = (try? await b) ?? []
        tags = (try? await t) ?? []
        stashes = (try? await s) ?? []
        remotes = (try? await r) ?? []
        metaLoadedOnce = true

        if let sel = selectedStash, let updated = stashes.first(where: { $0.ref == sel.ref }) {
            selectedStash = updated
        } else if let first = stashes.first {
            await selectStash(first)
        } else {
            selectedStash = nil
            selectedStashDiffFiles = []
        }
    }

    func checkoutBranch(_ name: String) async {
        await performAction(L10n.t("切换至 \(name)", "Checkout \(name)")) {
            try await GitService.checkoutBranch(at: self.repository.path, name: name)
            await self.loadBranchesAndMeta(force: true)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
        }
    }

    func createBranch(name: String, startPoint: String?, checkout: Bool) async {
        await performAction(L10n.t("创建分支 \(name)", "Create branch \(name)")) {
            try await GitService.createBranch(at: self.repository.path, name: name, startPoint: startPoint, checkout: checkout)
            await self.loadBranchesAndMeta(force: true)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
        }
    }

    func deleteBranch(_ name: String, force: Bool = false) async {
        await performAction(L10n.t("删除分支 \(name)", "Delete branch \(name)")) {
            try await GitService.deleteBranch(at: self.repository.path, name: name, force: force)
            await self.loadBranchesAndMeta(force: true)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
        }
    }

    func mergeBranch(_ name: String) async {
        await performAction(L10n.t("合并分支 \(name)", "Merge branch \(name)")) {
            try await GitService.mergeBranch(at: self.repository.path, name: name)
            await self.loadBranchesAndMeta(force: true)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
        }
    }

    func cleanMergedBranches() async {
        do {
            let merged = try await GitService.mergedLocalBranches(at: repository.path)
            guard !merged.isEmpty else {
                appStore?.showToast(L10n.t("没有可清理的已合并分支", "No merged branches to clean up"))
                return
            }
            for branch in merged {
                try? await GitService.deleteBranch(at: repository.path, name: branch, force: false)
            }
            await loadBranchesAndMeta(force: true)
            if historyLoadedOnce { await loadHistory(reset: true) }
            appStore?.showToast(L10n.t("已清理 \(merged.count) 个已合并分支", "Cleaned up \(merged.count) merged branches"))
        } catch {
            appStore?.showToast(L10n.t("清理失败：\(error.localizedDescription)", "Cleanup failed: \(error.localizedDescription)"), isError: true)
        }
    }

    func saveStash(message: String, includeUntracked: Bool) async {
        await performAction(L10n.t("保存贮藏", "Save stash")) {
            try await GitService.saveStash(at: self.repository.path, message: message, includeUntracked: includeUntracked)
            await self.loadBranchesAndMeta(force: true)
        }
    }

    func selectStash(_ stash: GitStash) async {
        selectedStash = stash
        selectedStashDiffFiles = (try? await GitService.stashDiff(at: repository.path, ref: stash.ref)) ?? []
    }

    func applyStash(_ stash: GitStash) async {
        await performAction(L10n.t("应用贮藏", "Apply stash")) {
            try await GitService.applyStash(at: self.repository.path, ref: stash.ref)
            await self.loadBranchesAndMeta(force: true)
        }
    }

    func popStash(_ stash: GitStash) async {
        await performAction(L10n.t("弹出贮藏", "Pop stash")) {
            try await GitService.popStash(at: self.repository.path, ref: stash.ref)
            await self.loadBranchesAndMeta(force: true)
        }
    }

    func dropStash(_ stash: GitStash) async {
        await performAction(L10n.t("删除贮藏", "Drop stash")) {
            try await GitService.dropStash(at: self.repository.path, ref: stash.ref)
            await self.loadBranchesAndMeta(force: true)
        }
    }

    func createTag(name: String, target: String?, message: String?) async {
        await performAction(L10n.t("创建标签 \(name)", "Create tag \(name)")) {
            try await GitService.createTag(at: self.repository.path, name: name, target: target, message: message)
            await self.loadBranchesAndMeta(force: true)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
        }
    }

    func deleteTag(_ name: String) async {
        await performAction(L10n.t("删除标签 \(name)", "Delete tag \(name)")) {
            try await GitService.deleteTag(at: self.repository.path, name: name)
            await self.loadBranchesAndMeta(force: true)
            if self.historyLoadedOnce { await self.loadHistory(reset: true) }
        }
    }

    func pushTag(_ name: String) async {
        await performAction(L10n.t("推送标签 \(name)", "Push tag \(name)")) {
            try await GitService.pushTag(at: self.repository.path, name: name)
        }
    }

    // MARK: - Single-Repo Stats

    func loadStats(force: Bool = false) async {
        if isLoadingStats { return }
        if !force && repoStats != nil { return }
        isLoadingStats = true
        defer { isLoadingStats = false }
        repoStats = await StatsService.loadSingleRepoStats(for: repository)
    }
}
