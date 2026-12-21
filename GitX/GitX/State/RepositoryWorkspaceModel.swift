import AppKit
import Foundation
import Observation

enum WorkspaceTab: String, CaseIterable, Identifiable, Sendable {
    case changes = "文件状态"
    case history = "提交历史"
    case branches = "分支贮藏"
    case stats = "仓库统计"

    var id: String { rawValue }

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
}

@Observable
@MainActor
final class RepositoryWorkspaceModel {
    let repository: SavedRepository

    var selectedTab: WorkspaceTab = .changes
    var branchesSubTab: BranchesSubTab = .branches
    var statusSummary: RepositoryStatusSummary = .init()
    var isBusy: Bool = false
    var busyMessage: String = ""
    var errorMessage: String?

    // Changes & Diff
    var changes: [GitFileChange] = []
    var fileFilterText: String = ""
    var useTreeView: Bool = false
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
    var historyAllBranches: Bool = true
    var historyIncludeRemotes: Bool = true
    var historyTopoOrder: Bool = true
    var historySearchQuery: String = ""
    var selectedCommit: GitCommit?
    var selectedCommitFiles: [CommitFileStat] = []
    var selectedCommitFilePath: String?
    var selectedCommitDiffFiles: [DiffFile] = []
    var isLoadingHistory: Bool = false
    var hasMoreCommits: Bool = true

    // Branches / Stashes / Tags / Remotes
    var branches: [GitBranch] = []
    var tags: [GitTag] = []
    var stashes: [GitStash] = []
    var remotes: [GitRemote] = []
    var selectedStash: GitStash?
    var selectedStashDiffFiles: [DiffFile] = []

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
        watcher = DirectoryWatcher(path: repository.path) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isBusy else { return }
                await self.refreshStatusAndChanges()
            }
        }
    }

    func stopWatching() {
        watcher?.stop()
        watcher = nil
    }

    // MARK: - Computed Lists

    var stagedFiles: [GitFileChange] {
        filterFiles(changes.filter { $0.isStaged && !$0.isConflicted })
    }

    var unstagedFiles: [GitFileChange] {
        filterFiles(changes.filter { $0.isUnstaged || $0.isUntracked || $0.isConflicted })
    }

    private func filterFiles(_ list: [GitFileChange]) -> [GitFileChange] {
        let query = fileFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return list }
        return list.filter { $0.path.lowercased().contains(query) }
    }

    var localBranches: [GitBranch] { branches.filter { !$0.isRemote } }
    var remoteBranches: [GitBranch] { branches.filter { $0.isRemote } }

    var canCommit: Bool {
        let hasMessage = !commitSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isAmend { return hasMessage && !isBusy }
        return hasMessage && !changes.filter({ $0.isStaged }).isEmpty && !isBusy
    }

    // MARK: - Loading & Refresh

    func loadInitial() async {
        await refreshStatusAndChanges()
        async let b = loadBranchesAndMeta()
        async let h = loadHistory(reset: true)
        _ = await (b, h)
        startWatchingIfNeeded()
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
            await loadBranchesAndMeta()
        case .stats:
            await loadStats(force: true)
        }
    }

    func refreshStatusAndChanges() async {
        let path = repository.path
        guard GitService.isGitRepository(at: path) else {
            statusSummary = .missing
            appStore?.statusSummaries[repository.id] = .missing
            return
        }
        async let summaryTask = GitService.statusSummary(at: path)
        async let changesTask = GitService.workingChanges(at: path)

        let summary = await summaryTask
        statusSummary = summary
        appStore?.statusSummaries[repository.id] = summary

        if let parsed = try? await changesTask {
            changes = parsed.changes
            // Keep selected file valid
            if let sel = selectedFile {
                let stillExists = parsed.changes.first { $0.path == sel.path && (selectedFileIsStaged ? $0.isStaged : ($0.isUnstaged || $0.isUntracked || $0.isConflicted)) }
                if let updated = stillExists {
                    selectedFile = updated
                    await loadDiff(for: updated, staged: selectedFileIsStaged)
                } else {
                    autoSelectFirstFile()
                }
            } else {
                autoSelectFirstFile()
            }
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
        }
        do {
            try await operation()
            await refreshStatusAndChanges()
            appStore?.showToast("\(label)完成")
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
            appStore?.showToast("暂存失败：\(error.localizedDescription)", isError: true)
        }
    }

    func unstageFile(_ file: GitFileChange) async {
        do {
            try await GitService.unstageFile(at: repository.path, filePath: file.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast("取消暂存失败：\(error.localizedDescription)", isError: true)
        }
    }

    func stageAll() async {
        do {
            try await GitService.stageAll(at: repository.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast("全部暂存失败：\(error.localizedDescription)", isError: true)
        }
    }

    func unstageAll() async {
        do {
            try await GitService.unstageAll(at: repository.path)
            await refreshStatusAndChanges()
        } catch {
            appStore?.showToast("取消全部暂存失败：\(error.localizedDescription)", isError: true)
        }
    }

    func discardFile(_ file: GitFileChange) async {
        do {
            try await GitService.discardFile(at: repository.path, file: file)
            await refreshStatusAndChanges()
            appStore?.showToast("已丢弃 \(file.fileName) 的改动")
        } catch {
            appStore?.showToast("丢弃失败：\(error.localizedDescription)", isError: true)
        }
    }

    func stageHunk(file: DiffFile, hunk: DiffHunk) async {
        do {
            try await GitService.stageHunk(at: repository.path, filePath: file.newPath, oldPath: file.oldPath, hunk: hunk)
            await refreshStatusAndChanges()
            appStore?.showToast("已暂存该代码块")
        } catch {
            appStore?.showToast("暂存代码块失败：\(error.localizedDescription)", isError: true)
        }
    }

    func unstageHunk(file: DiffFile, hunk: DiffHunk) async {
        do {
            try await GitService.unstageHunk(at: repository.path, filePath: file.newPath, oldPath: file.oldPath, hunk: hunk)
            await refreshStatusAndChanges()
            appStore?.showToast("已取消暂存该代码块")
        } catch {
            appStore?.showToast("取消暂存失败：\(error.localizedDescription)", isError: true)
        }
    }

    func discardHunk(file: DiffFile, hunk: DiffHunk) async {
        do {
            try await GitService.discardHunk(at: repository.path, filePath: file.newPath, oldPath: file.oldPath, hunk: hunk)
            await refreshStatusAndChanges()
            appStore?.showToast("已回滚该代码块")
        } catch {
            appStore?.showToast("回滚代码块失败：\(error.localizedDescription)", isError: true)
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
        busyMessage = amend ? "正在修补提交..." : "正在提交..."
        errorMessage = nil
        defer {
            isBusy = false
            busyMessage = ""
        }

        do {
            try await GitService.commit(at: repository.path, message: fullMessage, amend: amend)
            commitSummary = ""
            commitBody = ""
            isAmend = false
            if shouldPush {
                busyMessage = "正在推送..."
                try await GitService.push(at: repository.path)
                appStore?.showToast("已提交并推送到远端")
            } else {
                appStore?.showToast("提交成功")
            }
            await refreshStatusAndChanges()
            await loadHistory(reset: true)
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
            appStore?.showToast("AI 已生成提交信息")
        } catch {
            appStore?.showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Sync Actions

    func pull(rebase: Bool = false) async {
        await performAction(rebase ? "Pull (Rebase)" : "拉取") {
            try await GitService.pull(at: self.repository.path, rebase: rebase)
            await self.loadHistory(reset: true)
            await self.loadBranchesAndMeta()
        }
    }

    func push(tags: Bool = false, forceWithLease: Bool = false) async {
        await performAction(forceWithLease ? "强推 (with-lease)" : "推送") {
            try await GitService.push(at: self.repository.path, tags: tags, forceWithLease: forceWithLease)
            await self.loadBranchesAndMeta()
        }
    }

    func fetch(prune: Bool = true) async {
        await performAction("抓取远端") {
            try await GitService.fetch(at: self.repository.path, prune: prune)
            await self.loadHistory(reset: true)
            await self.loadBranchesAndMeta()
        }
    }

    // MARK: - History

    func loadHistory(reset: Bool = false) async {
        if isLoadingHistory { return }
        isLoadingHistory = true
        defer { isLoadingHistory = false }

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
            if reset {
                commits = fetched
            } else {
                let existing = Set(commits.map(\.hash))
                commits.append(contentsOf: fetched.filter { !existing.contains($0.hash) })
            }
            hasMoreCommits = fetched.count == pageSize
            graphRows = CommitGraphLayout.build(commits: commits)

            if reset, let first = commits.first {
                await selectCommit(first)
            } else if reset {
                selectedCommit = nil
                selectedCommitFiles = []
                selectedCommitDiffFiles = []
            }
        } catch {
            appStore?.showToast("加载历史失败：\(error.localizedDescription)", isError: true)
        }
    }

    func selectCommit(_ commit: GitCommit) async {
        selectedCommit = commit
        selectedCommitFilePath = nil
        selectedCommitDiffFiles = []
        do {
            let files = try await GitService.commitFiles(at: repository.path, hash: commit.hash)
            selectedCommitFiles = files
            if let first = files.first {
                await selectCommitFile(first.path)
            }
        } catch {
            selectedCommitFiles = []
        }
    }

    func selectCommitFile(_ filePath: String) async {
        guard let commit = selectedCommit else { return }
        selectedCommitFilePath = filePath
        do {
            selectedCommitDiffFiles = try await GitService.commitFileDiff(
                at: repository.path,
                hash: commit.hash,
                filePath: filePath
            )
        } catch {
            selectedCommitDiffFiles = []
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

    func copyToClipboard(_ text: String, label: String = "已复制") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        appStore?.showToast(label)
    }

    // MARK: - Branches, Stashes, Tags, Remotes

    func loadBranchesAndMeta() async {
        async let b = GitService.branches(at: repository.path)
        async let t = GitService.tags(at: repository.path)
        async let s = GitService.stashes(at: repository.path)
        async let r = GitService.remotes(at: repository.path)

        branches = (try? await b) ?? []
        tags = (try? await t) ?? []
        stashes = (try? await s) ?? []
        remotes = (try? await r) ?? []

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
        await performAction("切换至 \(name)") {
            try await GitService.checkoutBranch(at: self.repository.path, name: name)
            await self.loadBranchesAndMeta()
            await self.loadHistory(reset: true)
        }
    }

    func createBranch(name: String, startPoint: String?, checkout: Bool) async {
        await performAction("创建分支 \(name)") {
            try await GitService.createBranch(at: self.repository.path, name: name, startPoint: startPoint, checkout: checkout)
            await self.loadBranchesAndMeta()
            await self.loadHistory(reset: true)
        }
    }

    func deleteBranch(_ name: String, force: Bool = false) async {
        await performAction("删除分支 \(name)") {
            try await GitService.deleteBranch(at: self.repository.path, name: name, force: force)
            await self.loadBranchesAndMeta()
            await self.loadHistory(reset: true)
        }
    }

    func mergeBranch(_ name: String) async {
        await performAction("合并分支 \(name)") {
            try await GitService.mergeBranch(at: self.repository.path, name: name)
            await self.loadBranchesAndMeta()
            await self.loadHistory(reset: true)
        }
    }

    func cleanMergedBranches() async {
        do {
            let merged = try await GitService.mergedLocalBranches(at: repository.path)
            guard !merged.isEmpty else {
                appStore?.showToast("没有可清理的已合并分支")
                return
            }
            for branch in merged {
                try? await GitService.deleteBranch(at: repository.path, name: branch, force: false)
            }
            await loadBranchesAndMeta()
            await loadHistory(reset: true)
            appStore?.showToast("已清理 \(merged.count) 个已合并分支")
        } catch {
            appStore?.showToast("清理失败：\(error.localizedDescription)", isError: true)
        }
    }

    func saveStash(message: String, includeUntracked: Bool) async {
        await performAction("保存贮藏") {
            try await GitService.saveStash(at: self.repository.path, message: message, includeUntracked: includeUntracked)
            await self.loadBranchesAndMeta()
        }
    }

    func selectStash(_ stash: GitStash) async {
        selectedStash = stash
        selectedStashDiffFiles = (try? await GitService.stashDiff(at: repository.path, ref: stash.ref)) ?? []
    }

    func applyStash(_ stash: GitStash) async {
        await performAction("应用贮藏") {
            try await GitService.applyStash(at: self.repository.path, ref: stash.ref)
            await self.loadBranchesAndMeta()
        }
    }

    func popStash(_ stash: GitStash) async {
        await performAction("弹出贮藏") {
            try await GitService.popStash(at: self.repository.path, ref: stash.ref)
            await self.loadBranchesAndMeta()
        }
    }

    func dropStash(_ stash: GitStash) async {
        await performAction("删除贮藏") {
            try await GitService.dropStash(at: self.repository.path, ref: stash.ref)
            await self.loadBranchesAndMeta()
        }
    }

    func createTag(name: String, target: String?, message: String?) async {
        await performAction("创建标签 \(name)") {
            try await GitService.createTag(at: self.repository.path, name: name, target: target, message: message)
            await self.loadBranchesAndMeta()
            await self.loadHistory(reset: true)
        }
    }

    func deleteTag(_ name: String) async {
        await performAction("删除标签 \(name)") {
            try await GitService.deleteTag(at: self.repository.path, name: name)
            await self.loadBranchesAndMeta()
            await self.loadHistory(reset: true)
        }
    }

    func pushTag(_ name: String) async {
        await performAction("推送标签 \(name)") {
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
