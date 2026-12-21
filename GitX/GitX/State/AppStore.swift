import AppKit
import Foundation
import Observation
import SwiftUI

struct ToastItem: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let isError: Bool
}

@Observable
@MainActor
final class AppStore {
    var groups: [RepositoryGroup] = []
    var repositories: [SavedRepository] = []
    var statusSummaries: [UUID: RepositoryStatusSummary] = [:]
    var openTabRepoIds: [UUID] = []
    var pinnedTabRepoIds: Set<UUID> = []
    var recentRepoIds: [UUID] = []
    var showRepoRefDrawer: Bool = true
    var selectedDestination: NavigationDestination = .dashboard {
        didSet {
            if case let .repository(id) = selectedDestination {
                recordRepositoryVisit(id)
            }
        }
    }
    var searchText: String = ""
    var activeFilter: RepoFilter = .all
    var settings: AppSettings = AppSettings()

    private var workspaceCache: [UUID: RepositoryWorkspaceModel] = [:]
    private var isBootstrappingStore: Bool = true

    var globalStats: StatsSnapshot?
    var isLoadingGlobalStats: Bool = false
    var isRefreshingStatuses: Bool = false
    var isBatchFetching: Bool = false
    var batchProgressText: String = ""
    var toast: ToastItem?

    // Sheet & overlay state
    var isSidebarVisible: Bool = true
    var showCloneSheet: Bool = false
    var showScanSheet: Bool = false
    var showSourcetreeImportSheet: Bool = false
    var showNewGroupSheet: Bool = false
    var showQuickSwitcher: Bool = false
    var showSettingsWindowHint: Bool = false

    private let persistence: RepoStorePersistence
    private var toastTask: Task<Void, Never>?

    init(persistence: RepoStorePersistence = .shared) {
        self.persistence = persistence
        let catalog = persistence.loadCatalog()
        self.groups = catalog.groups.sorted { $0.sortOrder < $1.sortOrder }
        self.repositories = catalog.repositories
        self.settings = persistence.loadSettings()

        let validIds = Set(catalog.repositories.map(\.id))
        let restoredOpen = (catalog.openTabRepoIds ?? []).filter { validIds.contains($0) }
        let restoredPinned = Set((catalog.pinnedTabRepoIds ?? []).filter { validIds.contains($0) && restoredOpen.contains($0) })
        self.pinnedTabRepoIds = restoredPinned
        self.openTabRepoIds = restoredOpen.filter { restoredPinned.contains($0) } + restoredOpen.filter { !restoredPinned.contains($0) }
        self.recentRepoIds = self.openTabRepoIds
        self.isBootstrappingStore = false

        if NSApp != nil {
            applyAppearance()
        }
    }

    // MARK: - Active Tabs & Workspace Cache

    func workspaceModel(for repo: SavedRepository) -> RepositoryWorkspaceModel {
        if let cached = workspaceCache[repo.id] {
            return cached
        }
        let created = RepositoryWorkspaceModel(repository: repo, appStore: self)
        workspaceCache[repo.id] = created
        return created
    }

    func openRepository(_ repoId: UUID) {
        guard repositories.contains(where: { $0.id == repoId }) else { return }
        selectedDestination = .repository(repoId)
    }

    private func recordRepositoryVisit(_ repoId: UUID) {
        guard !isBootstrappingStore, repositories.contains(where: { $0.id == repoId }) else { return }
        var didChangeTabs = false
        if !openTabRepoIds.contains(repoId) {
            openTabRepoIds.append(repoId)
            didChangeTabs = true
        }
        recentRepoIds.removeAll { $0 == repoId }
        recentRepoIds.insert(repoId, at: 0)
        if didChangeTabs {
            saveCatalog()
        }
    }

    func closeTab(_ repoId: UUID) {
        guard let idx = openTabRepoIds.firstIndex(of: repoId) else { return }
        openTabRepoIds.remove(at: idx)
        pinnedTabRepoIds.remove(repoId)
        recentRepoIds.removeAll { $0 == repoId }

        if let model = workspaceCache.removeValue(forKey: repoId) {
            model.stopWatching()
        }

        if case let .repository(activeId) = selectedDestination, activeId == repoId {
            if !openTabRepoIds.isEmpty {
                let nextIdx = min(idx, openTabRepoIds.count - 1)
                selectedDestination = .repository(openTabRepoIds[nextIdx])
            } else {
                selectedDestination = .dashboard
            }
        }
        saveCatalog()
    }

    func closeOtherTabs(keeping repoId: UUID) {
        let toClose = openTabRepoIds.filter { $0 != repoId && !pinnedTabRepoIds.contains($0) }
        for id in toClose {
            openTabRepoIds.removeAll { $0 == id }
            recentRepoIds.removeAll { $0 == id }
            if let model = workspaceCache.removeValue(forKey: id) {
                model.stopWatching()
            }
        }
        if !openTabRepoIds.contains(repoId), repositories.contains(where: { $0.id == repoId }) {
            openTabRepoIds.append(repoId)
        }
        selectedDestination = .repository(repoId)
        saveCatalog()
    }

    func closeAllUnpinnedTabs() {
        let toClose = openTabRepoIds.filter { !pinnedTabRepoIds.contains($0) }
        for id in toClose {
            openTabRepoIds.removeAll { $0 == id }
            recentRepoIds.removeAll { $0 == id }
            if let model = workspaceCache.removeValue(forKey: id) {
                model.stopWatching()
            }
        }
        if case let .repository(activeId) = selectedDestination, !openTabRepoIds.contains(activeId) {
            selectedDestination = openTabRepoIds.first.map { .repository($0) } ?? .dashboard
        }
        saveCatalog()
    }

    func togglePinTab(_ repoId: UUID) {
        if !openTabRepoIds.contains(repoId) {
            openTabRepoIds.append(repoId)
        }
        if pinnedTabRepoIds.contains(repoId) {
            pinnedTabRepoIds.remove(repoId)
        } else {
            pinnedTabRepoIds.insert(repoId)
        }
        let pinned = openTabRepoIds.filter { pinnedTabRepoIds.contains($0) }
        let unpinned = openTabRepoIds.filter { !pinnedTabRepoIds.contains($0) }
        openTabRepoIds = pinned + unpinned
        saveCatalog()
    }

    func switchToPreviousRepository() {
        let validIds = Set(repositories.map(\.id))
        let currentId: UUID?
        if case let .repository(id) = selectedDestination {
            currentId = id
        } else {
            currentId = nil
        }

        if let prevId = recentRepoIds.first(where: { $0 != currentId && validIds.contains($0) }) {
            selectedDestination = .repository(prevId)
        } else if let fallbackId = openTabRepoIds.first(where: { $0 != currentId && validIds.contains($0) }) {
            selectedDestination = .repository(fallbackId)
        }
    }

    func selectAdjacentOpenTab(delta: Int) {
        guard !openTabRepoIds.isEmpty else { return }
        if case let .repository(activeId) = selectedDestination,
           let idx = openTabRepoIds.firstIndex(of: activeId) {
            let count = openTabRepoIds.count
            let next = (idx + delta + count) % count
            selectedDestination = .repository(openTabRepoIds[next])
        } else if let first = openTabRepoIds.first {
            selectedDestination = .repository(first)
        }
    }

    func selectActiveWorkspaceTab(_ tab: WorkspaceTab) {
        guard case let .repository(activeId) = selectedDestination,
              let repo = repositories.first(where: { $0.id == activeId }) else { return }
        workspaceModel(for: repo).selectedTab = tab
    }

    var previousRepositoryName: String? {
        let currentId: UUID?
        if case let .repository(id) = selectedDestination { currentId = id } else { currentId = nil }
        let validIds = Set(repositories.map(\.id))
        guard let prevId = recentRepoIds.first(where: { $0 != currentId && validIds.contains($0) }) else {
            return nil
        }
        return repositories.first(where: { $0.id == prevId })?.name
    }

    // MARK: - Theme & Appearance

    func setThemeMode(_ mode: AppThemeMode) {
        settings.themeMode = mode
        saveSettings()
        applyAppearance()
    }

    func toggleDarkMode() {
        let isCurrentlyDark: Bool
        switch settings.themeMode {
        case .dark:
            isCurrentlyDark = true
        case .light:
            isCurrentlyDark = false
        case .system:
            let match = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            isCurrentlyDark = (match == .darkAqua)
        }
        setThemeMode(isCurrentlyDark ? .light : .dark)
    }

    func applyAppearance() {
        guard let app = NSApp else { return }
        switch settings.themeMode {
        case .system:
            app.appearance = nil
        case .light:
            app.appearance = NSAppearance(named: .aqua)
        case .dark:
            app.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: - Computed Summaries

    var selectedRepository: SavedRepository? {
        guard case let .repository(id) = selectedDestination else { return nil }
        return repositories.first { $0.id == id }
    }

    var dirtyCount: Int {
        repositories.filter { (statusSummaries[$0.id]?.totalDirtyCount ?? 0) > 0 && statusSummaries[$0.id]?.isMissing != true }.count
    }

    var unpushedCount: Int {
        repositories.filter { (statusSummaries[$0.id]?.hasUnpushed ?? false) && statusSummaries[$0.id]?.isMissing != true }.count
    }

    var missingCount: Int {
        repositories.filter { statusSummaries[$0.id]?.isMissing == true }.count
    }

    var filteredRepositories: [SavedRepository] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return repositories.filter { repo in
            let summary = statusSummaries[repo.id]
            let matchesFilter: Bool
            switch activeFilter {
            case .all:
                matchesFilter = true
            case .dirty:
                matchesFilter = (summary?.totalDirtyCount ?? 0) > 0 && summary?.isMissing != true
            case .unpushed:
                matchesFilter = (summary?.hasUnpushed ?? false) && summary?.isMissing != true
            case .missing:
                matchesFilter = summary?.isMissing == true
            }
            guard matchesFilter else { return false }
            if query.isEmpty { return true }
            return repo.name.lowercased().contains(query) || repo.path.lowercased().contains(query)
        }
    }

    func repositories(in groupId: UUID?) -> [SavedRepository] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return repositories.filter { repo in
            guard repo.groupId == groupId else { return false }
            if query.isEmpty { return true }
            return repo.name.lowercased().contains(query) || repo.path.lowercased().contains(query)
        }
    }

    func count(for filter: RepoFilter) -> Int {
        switch filter {
        case .all: return repositories.count
        case .dirty: return dirtyCount
        case .unpushed: return unpushedCount
        case .missing: return missingCount
        }
    }

    // MARK: - Persistence

    func saveCatalog() {
        persistence.saveCatalog(PersistedRepoCatalog(
            groups: groups,
            repositories: repositories,
            openTabRepoIds: openTabRepoIds,
            pinnedTabRepoIds: Array(pinnedTabRepoIds)
        ))
    }

    func saveSettings() {
        persistence.saveSettings(settings)
    }

    // MARK: - Toast

    func showToast(_ message: String, isError: Bool = false) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            toast = ToastItem(message: message, isError: isError)
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 4.0 : 2.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self?.toast = nil
            }
        }
    }

    // MARK: - Bootstrap & Refresh

    func bootstrap() async {
        applyAppearance()
        await refreshAllStatuses()
        if !repositories.isEmpty && globalStats == nil {
            await loadGlobalStats()
        }
    }

    func refreshAllStatuses() async {
        let snapshot = repositories
        guard !snapshot.isEmpty else {
            statusSummaries = [:]
            return
        }
        isRefreshingStatuses = true
        defer { isRefreshingStatuses = false }

        let maxConcurrency = 6
        var updated: [UUID: RepositoryStatusSummary] = [:]

        await withTaskGroup(of: (UUID, RepositoryStatusSummary).self) { group in
            var iterator = snapshot.makeIterator()
            var running = 0

            func enqueueNext() {
                if let repo = iterator.next() {
                    running += 1
                    group.addTask {
                        let summary = await GitService.statusSummary(at: repo.path)
                        return (repo.id, summary)
                    }
                }
            }

            while running < maxConcurrency {
                let before = running
                enqueueNext()
                if running == before { break }
            }

            while let (id, summary) = await group.next() {
                running -= 1
                updated[id] = summary
                enqueueNext()
            }
        }

        statusSummaries = updated
    }

    func refreshStatus(for repoId: UUID) async {
        guard let repo = repositories.first(where: { $0.id == repoId }) else { return }
        let summary = await GitService.statusSummary(at: repo.path)
        statusSummaries[repoId] = summary
    }

    func loadGlobalStats(force: Bool = false) async {
        if isLoadingGlobalStats { return }
        if !force && globalStats != nil { return }
        isLoadingGlobalStats = true
        defer { isLoadingGlobalStats = false }
        globalStats = await StatsService.loadGlobalStats(for: repositories)
    }

    // MARK: - Batch Operations

    func fetchAllRepositories() async {
        let validRepos = repositories.filter { statusSummaries[$0.id]?.isMissing != true && GitService.isGitRepository(at: $0.path) }
        guard !validRepos.isEmpty else {
            showToast("没有可抓取的有效仓库", isError: false)
            return
        }
        isBatchFetching = true
        defer {
            isBatchFetching = false
            batchProgressText = ""
        }

        var successCount = 0
        var failCount = 0
        for (index, repo) in validRepos.enumerated() {
            batchProgressText = "正在抓取 \(index + 1)/\(validRepos.count)：\(repo.name)"
            do {
                try await GitService.fetch(at: repo.path, prune: true)
                successCount += 1
                await refreshStatus(for: repo.id)
            } catch {
                failCount += 1
            }
        }

        if failCount == 0 {
            showToast("全部抓取完成，共更新 \(successCount) 个仓库")
        } else {
            showToast("抓取完成：成功 \(successCount) 个，失败 \(failCount) 个", isError: true)
        }
    }

    func fetchSingleRepository(_ repo: SavedRepository) async {
        do {
            try await GitService.fetch(at: repo.path, prune: true)
            await refreshStatus(for: repo.id)
            showToast("已抓取 \(repo.name) 的远端更新")
        } catch {
            showToast("抓取失败：\(error.localizedDescription)", isError: true)
        }
    }

    func cleanupMissingRepositories() {
        let missingIds = Set(repositories.filter {
            statusSummaries[$0.id]?.isMissing == true || !GitService.isGitRepository(at: $0.path)
        }.map(\.id))
        guard !missingIds.isEmpty else {
            showToast("没有检测到失效仓库")
            return
        }
        repositories.removeAll { missingIds.contains($0.id) }
        openTabRepoIds.removeAll { missingIds.contains($0) }
        pinnedTabRepoIds.subtract(missingIds)
        recentRepoIds.removeAll { missingIds.contains($0) }
        for id in missingIds {
            statusSummaries.removeValue(forKey: id)
            workspaceCache.removeValue(forKey: id)?.stopWatching()
        }
        if case let .repository(activeId) = selectedDestination, missingIds.contains(activeId) {
            selectedDestination = openTabRepoIds.first.map { .repository($0) } ?? .dashboard
        }
        saveCatalog()
        showToast("已清理 \(missingIds.count) 个失效仓库记录")
    }

    // MARK: - Group & Repository Management

    @discardableResult
    func ensureGroup(named rawName: String) -> RepositoryGroup {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = groups.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return existing
        }
        let group = RepositoryGroup(name: name, isExpanded: true, sortOrder: groups.count)
        groups.append(group)
        saveCatalog()
        return group
    }

    func toggleGroupExpanded(_ groupId: UUID) {
        if let idx = groups.firstIndex(where: { $0.id == groupId }) {
            groups[idx].isExpanded.toggle()
            saveCatalog()
        }
    }

    func deleteGroup(_ groupId: UUID) {
        for idx in repositories.indices where repositories[idx].groupId == groupId {
            repositories[idx].groupId = nil
        }
        groups.removeAll { $0.id == groupId }
        saveCatalog()
    }

    func addRepository(path: String, name: String? = nil, groupId: UUID? = nil, selectAfter: Bool = false) async {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        if let existing = repositories.first(where: { URL(fileURLWithPath: $0.path).standardizedFileURL.path == normalized }) {
            if selectAfter {
                selectedDestination = .repository(existing.id)
            }
            showToast("仓库 \(existing.name) 已在列表中")
            return
        }
        let repoName = name ?? (normalized as NSString).lastPathComponent
        let repo = SavedRepository(name: repoName, path: normalized, groupId: groupId)
        repositories.append(repo)
        saveCatalog()
        await refreshStatus(for: repo.id)
        if selectAfter {
            selectedDestination = .repository(repo.id)
        }
        showToast("已添加仓库 \(repoName)")
        Task { await loadGlobalStats(force: true) }
    }

    func addLocalRepositoryPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "添加仓库"
        panel.message = "请选择一个或多个本地 Git 仓库目录"

        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task {
            var added = 0
            for url in urls {
                if GitService.isGitRepository(at: url.path) {
                    await addRepository(path: url.path, selectAfter: urls.count == 1)
                    added += 1
                }
            }
            if added == 0 {
                showToast("所选目录不是有效的 Git 仓库（缺少 .git）", isError: true)
            }
        }
    }

    func initNewRepositoryPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "初始化仓库"
        panel.message = "选择或新建一个目录以初始化 Git 仓库"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                try await GitService.initRepository(at: url.path)
                await addRepository(path: url.path, selectAfter: true)
                showToast("已初始化新仓库 \(url.lastPathComponent)")
            } catch {
                showToast("初始化失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    func importRepositories(_ items: [SourcetreeImportItem]) async {
        var addedCount = 0
        let existingPaths = Set(repositories.map { URL(fileURLWithPath: $0.path).standardizedFileURL.path })

        for item in items {
            let normalized = URL(fileURLWithPath: item.path).standardizedFileURL.path
            guard !existingPaths.contains(normalized) else { continue }
            var groupId: UUID?
            if let groupName = item.groupName, !groupName.isEmpty {
                groupId = ensureGroup(named: groupName).id
            }
            let repo = SavedRepository(name: item.name, path: normalized, groupId: groupId)
            repositories.append(repo)
            addedCount += 1
        }

        if addedCount > 0 {
            saveCatalog()
            await refreshAllStatuses()
            showToast("成功导入 \(addedCount) 个仓库")
            Task { await loadGlobalStats(force: true) }
        } else {
            showToast("没有新的仓库需要导入")
        }
    }

    func removeRepository(_ repoId: UUID) {
        repositories.removeAll { $0.id == repoId }
        statusSummaries.removeValue(forKey: repoId)
        openTabRepoIds.removeAll { $0 == repoId }
        pinnedTabRepoIds.remove(repoId)
        recentRepoIds.removeAll { $0 == repoId }
        workspaceCache.removeValue(forKey: repoId)?.stopWatching()
        if case let .repository(activeId) = selectedDestination, activeId == repoId {
            selectedDestination = openTabRepoIds.first.map { .repository($0) } ?? .dashboard
        }
        saveCatalog()
        showToast("已从列表移除（不会删除本地文件）")
    }

    func togglePin(_ repoId: UUID) {
        if let idx = repositories.firstIndex(where: { $0.id == repoId }) {
            repositories[idx].isPinned.toggle()
            saveCatalog()
        }
    }

    func renameGroup(_ groupId: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = groups.firstIndex(where: { $0.id == groupId }) else { return }
        groups[idx].name = trimmed
        saveCatalog()
    }

    func moveRepository(_ repoId: UUID, toGroup groupId: UUID?) {
        moveRepository(repoId, toGroup: groupId, before: nil, pin: false)
    }

    func moveRepository(_ repoId: UUID, toGroup groupId: UUID?, before targetRepoId: UUID? = nil, pin: Bool = false) {
        guard let sourceIdx = repositories.firstIndex(where: { $0.id == repoId }) else { return }
        let previousGroupId = repositories[sourceIdx].groupId
        let previousPinned = repositories[sourceIdx].isPinned

        var moving = repositories[sourceIdx]
        moving.groupId = groupId
        moving.isPinned = pin

        if let targetRepoId, targetRepoId != repoId, let targetIdx = repositories.firstIndex(where: { $0.id == targetRepoId }) {
            repositories.remove(at: sourceIdx)
            let insertionIdx = sourceIdx < targetIdx ? targetIdx - 1 : targetIdx
            repositories.insert(moving, at: max(0, min(insertionIdx, repositories.count)))
        } else {
            repositories[sourceIdx] = moving
        }

        // Auto-expand destination group so the user immediately sees the dropped repository.
        if let groupId, let groupIdx = groups.firstIndex(where: { $0.id == groupId }), !groups[groupIdx].isExpanded {
            groups[groupIdx].isExpanded = true
        }

        saveCatalog()

        if previousGroupId != groupId || previousPinned != pin {
            if pin {
                showToast("已将「\(moving.name)」置顶")
            } else if let groupId, let groupName = groups.first(where: { $0.id == groupId })?.name {
                showToast("已移动「\(moving.name)」到「\(groupName)」")
            } else {
                showToast("已将「\(moving.name)」移至未分组")
            }
        }
    }

    // MARK: - External Actions

    func openInFinder(_ repo: SavedRepository) {
        guard FileManager.default.fileExists(atPath: repo.path) else {
            showToast("本地目录不存在：\(repo.path)", isError: true)
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: repo.path)])
    }

    func openInTerminal(_ repo: SavedRepository) {
        guard FileManager.default.fileExists(atPath: repo.path) else {
            showToast("本地目录不存在：\(repo.path)", isError: true)
            return
        }
        let terminalURL = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([URL(fileURLWithPath: repo.path)], withApplicationAt: terminalURL, configuration: config)
    }

    func openRemoteInBrowser(_ repo: SavedRepository) {
        guard let remoteRaw = statusSummaries[repo.id]?.remoteURL,
              let webURL = GitService.convertRemoteToWebURL(remoteRaw) else {
            showToast("未检测到可用的远端 HTTP 地址", isError: true)
            return
        }
        NSWorkspace.shared.open(webURL)
    }
}
