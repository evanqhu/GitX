import AppKit
import Foundation
import Testing
@testable import GitX

struct DiffParserTests {
    @Test func parsesMultiHunkDiffAndInlineHighlights() {
        let diff = """
        diff --git a/Sources/App.swift b/Sources/App.swift
        index 1111111..2222222 100644
        --- a/Sources/App.swift
        +++ b/Sources/App.swift
        @@ -1,3 +1,3 @@
         import Foundation
        -let greeting = "Hello World"
        +let greeting = "Hello GitX"
         print(greeting)
        @@ -10,2 +10,3 @@
         func run() {
        +    print("done")
         }
        """

        let files = DiffParser.parse(diffText: diff)
        #expect(files.count == 1)
        let file = files[0]
        #expect(file.newPath == "Sources/App.swift")
        #expect(file.hunks.count == 2)
        #expect(file.additionsCount == 2)
        #expect(file.deletionsCount == 1)

        let firstHunk = file.hunks[0]
        #expect(firstHunk.lines.count == 4)
        let delLine = firstHunk.lines[1]
        let addLine = firstHunk.lines[2]
        #expect(delLine.kind == .deletion)
        #expect(delLine.oldLineNumber == 2)
        #expect(addLine.kind == .addition)
        #expect(addLine.newLineNumber == 2)
        #expect(!delLine.highlightRanges.isEmpty)
        #expect(!addLine.highlightRanges.isEmpty)

        let patch = DiffParser.buildHunkPatch(filePath: file.newPath, oldPath: file.oldPath, hunk: firstHunk)
        #expect(patch.hasPrefix("diff --git a/Sources/App.swift b/Sources/App.swift\n"))
        #expect(patch.contains("@@ -1,3 +1,3 @@"))
        #expect(patch.hasSuffix("\n"))
    }
}

struct CommitGraphLayoutTests {
    @Test func computesLinearBranchedAndMergedLanes() {
        let now = Date()
        let commits = [
            GitCommit(hash: "m1", shortHash: "m1", parents: ["a2", "b1"], authorName: "Dev", authorEmail: "d@e.com", authorDate: now, subject: "Merge branch", body: "", refs: []),
            GitCommit(hash: "b1", shortHash: "b1", parents: ["a1"], authorName: "Dev", authorEmail: "d@e.com", authorDate: now, subject: "Feature commit", body: "", refs: []),
            GitCommit(hash: "a2", shortHash: "a2", parents: ["a1"], authorName: "Dev", authorEmail: "d@e.com", authorDate: now, subject: "Main commit", body: "", refs: []),
            GitCommit(hash: "a1", shortHash: "a1", parents: [], authorName: "Dev", authorEmail: "d@e.com", authorDate: now, subject: "Initial", body: "", refs: [])
        ]

        let rows = CommitGraphLayout.build(commits: commits)
        #expect(rows.count == 4)
        #expect(rows[0].lane == 0)
        #expect(rows[0].outgoingEdges.count == 2)
        #expect(rows[1].lane == 1)
        #expect(rows[2].lane == 0)
        #expect(rows[2].outgoingEdges.first?.toLane == rows[3].lane)
        #expect(rows[3].incomingEdges.count == 1)
    }
}

struct GitStatusParserTests {
    @Test func parsesPorcelainV2Entries() {
        let raw = [
            "# branch.head main",
            "# branch.upstream origin/main",
            "# branch.ab +3 -1",
            "1 M. N... 100644 100644 100644 abcdef1 abcdef2 staged.swift",
            "1 .M N... 100644 100644 100644 abcdef1 abcdef2 unstaged.swift",
            "1 MM N... 100644 100644 100644 abcdef1 abcdef2 both.swift",
            "2 R. N... 100644 100644 100644 abcdef1 abcdef2 R100 new.swift",
            "old.swift",
            "u UU N... 100644 100644 100644 100644 a b c conflict.swift",
            "? untracked.txt"
        ].joined(separator: "\0") + "\0"

        let parsed = GitService.parsePorcelainV2Status(raw)
        #expect(parsed.branch == "main")
        #expect(parsed.upstream == "origin/main")
        #expect(parsed.ahead == 3)
        #expect(parsed.behind == 1)
        #expect(parsed.changes.count == 6)

        #expect(parsed.changes[0].isStaged && !parsed.changes[0].isUnstaged)
        #expect(!parsed.changes[1].isStaged && parsed.changes[1].isUnstaged)
        #expect(parsed.changes[2].isStaged && parsed.changes[2].isUnstaged)
        #expect(parsed.changes[3].path == "new.swift" && parsed.changes[3].oldPath == "old.swift")
        #expect(parsed.changes[4].isConflicted)
        #expect(parsed.changes[5].isUntracked)
    }

    @Test func convertsRemoteURLsToWebURL() {
        #expect(GitService.convertRemoteToWebURL("git@github.com:zcnovice/GitX.git")?.absoluteString == "https://github.com/zcnovice/GitX")
        #expect(GitService.convertRemoteToWebURL("https://github.com/zcnovice/GitX.git")?.absoluteString == "https://github.com/zcnovice/GitX")
        #expect(GitService.convertRemoteToWebURL("ssh://git@gitee.com/user/repo.git")?.absoluteString == "https://gitee.com/user/repo")
    }
}

struct StatsCalculationTests {
    @Test func computesStreaksAndHeatmapGrid() {
        let cal = Calendar(identifier: .gregorian)
        let fmt = DateFormatter()
        fmt.calendar = cal
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"

        let today = cal.startOfDay(for: Date())
        let dayMinus1 = cal.date(byAdding: .day, value: -1, to: today)!
        let dayMinus2 = cal.date(byAdding: .day, value: -2, to: today)!
        let dayMinus10 = cal.date(byAdding: .day, value: -10, to: today)!
        let dayMinus11 = cal.date(byAdding: .day, value: -11, to: today)!
        let dayMinus12 = cal.date(byAdding: .day, value: -12, to: today)!
        let dayMinus13 = cal.date(byAdding: .day, value: -13, to: today)!

        let counts: [String: [String: Int]] = [
            fmt.string(from: today): ["GitX": 2, "Wnova": 1],
            fmt.string(from: dayMinus1): ["GitX": 4],
            fmt.string(from: dayMinus2): ["Wnova": 1],
            fmt.string(from: dayMinus10): ["GitX": 1],
            fmt.string(from: dayMinus11): ["GitX": 1],
            fmt.string(from: dayMinus12): ["GitX": 1],
            fmt.string(from: dayMinus13): ["GitX": 1]
        ]

        let repoMeta = [
            (UUID(), "GitX", 0),
            (UUID(), "Wnova", 1)
        ]

        let snapshot = StatsService.buildStatsSnapshot(dailyRepoCounts: counts, repoMeta: repoMeta, today: today)
        #expect(snapshot.weeks.count == 53)
        #expect(snapshot.totalCommits == 12)
        #expect(snapshot.todayCommits == 3)
        #expect(snapshot.currentStreak == 3)
        #expect(snapshot.longestStreak == 4)
        #expect(snapshot.activeDays == 7)
        #expect(snapshot.repoActivity.first?.name == "GitX")
        #expect(snapshot.repoActivity.first?.commitCount == 10)
    }
}

struct GitServiceIntegrationTests {
    @Test func endToEndRepoLifecycleAndHunkStaging() async throws {
        let tempRoot = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let path = tempRoot.path
        try await GitService.initRepository(at: path)
        try await GitService.writeLocalConfig(at: path, key: "user.name", value: "GitX Tester")
        try await GitService.writeLocalConfig(at: path, key: "user.email", value: "tester@example.com")

        // Create initial multi-section file and commit
        let fileURL = tempRoot.appendingPathComponent("demo.txt")
        let initialLines = (1...25).map { "line \($0)" }.joined(separator: "\n") + "\n"
        try initialLines.write(to: fileURL, atomically: true, encoding: .utf8)

        try await GitService.stageAll(at: path)
        try await GitService.commit(at: path, message: "feat: initial demo")

        // Modify two well-separated lines to produce 2 hunks
        var modifiedLines = (1...25).map { "line \($0)" }
        modifiedLines[1] = "line 2 modified"
        modifiedLines[22] = "line 23 modified"
        try (modifiedLines.joined(separator: "\n") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)

        let working = try await GitService.workingChanges(at: path)
        #expect(working.changes.count == 1)
        let demoChange = working.changes[0]
        #expect(demoChange.isUnstaged)

        let diffFiles = try await GitService.diff(at: path, file: demoChange, staged: false)
        #expect(diffFiles.count == 1)
        #expect(diffFiles[0].hunks.count == 2)

        // Stage ONLY first hunk
        try await GitService.stageHunk(
            at: path,
            filePath: diffFiles[0].newPath,
            oldPath: diffFiles[0].oldPath,
            hunk: diffFiles[0].hunks[0]
        )

        let afterPartialStage = try await GitService.workingChanges(at: path)
        #expect(afterPartialStage.changes[0].isStaged)
        #expect(afterPartialStage.changes[0].isUnstaged)

        try await GitService.commit(at: path, message: "feat: stage first hunk only")

        // Save and pop stash for remaining second hunk
        try await GitService.saveStash(at: path, message: "temp stash", includeUntracked: false)
        let stashes = try await GitService.stashes(at: path)
        #expect(stashes.count == 1)
        try await GitService.popStash(at: path, ref: stashes[0].ref)

        // Branch creation & commit log
        try await GitService.createBranch(at: path, name: "feat/branch-test", checkout: true)
        let branches = try await GitService.branches(at: path)
        #expect(branches.contains { $0.name == "feat/branch-test" && $0.isCurrent })

        let log = try await GitService.commitLog(at: path)
        #expect(log.count == 2)

        let stats = await StatsService.loadSingleRepoStats(
            for: SavedRepository(name: "TempRepo", path: path)
        )
        #expect(stats.totalCommits == 2)
        #expect(stats.todayCommits == 2)
    }
}

struct SourcetreeImporterTests {
    @Test func parsesSynthesizedKeyedArchiverPlistWithNestedGroups() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>$archiver</key>
            <string>NSKeyedArchiver</string>
            <key>$version</key>
            <integer>100000</integer>
            <key>$top</key>
            <dict>
                <key>root</key>
                <dict><key>CF$UID</key><integer>1</integer></dict>
            </dict>
            <key>$objects</key>
            <array>
                <string>$null</string>
                <dict>
                    <key>NS.objects</key>
                    <array>
                        <dict><key>CF$UID</key><integer>2</integer></dict>
                        <dict><key>CF$UID</key><integer>8</integer></dict>
                    </array>
                </dict>
                <dict>
                    <key>isLeaf</key>
                    <false/>
                    <key>name</key>
                    <dict><key>CF$UID</key><integer>3</integer></dict>
                    <key>children</key>
                    <dict><key>CF$UID</key><integer>4</integer></dict>
                </dict>
                <string>Work</string>
                <dict>
                    <key>NS.objects</key>
                    <array>
                        <dict><key>CF$UID</key><integer>5</integer></dict>
                    </array>
                </dict>
                <dict>
                    <key>isLeaf</key>
                    <true/>
                    <key>name</key>
                    <dict><key>CF$UID</key><integer>6</integer></dict>
                    <key>path</key>
                    <dict><key>CF$UID</key><integer>7</integer></dict>
                </dict>
                <string>DemoRepo</string>
                <string>/tmp/nonexistent/DemoRepo</string>
                <dict>
                    <key>isLeaf</key>
                    <integer>1</integer>
                    <key>name</key>
                    <dict><key>CF$UID</key><integer>9</integer></dict>
                    <key>path</key>
                    <dict><key>CF$UID</key><integer>10</integer></dict>
                </dict>
                <string>RootRepo</string>
                <string>/tmp/nonexistent/RootRepo</string>
            </array>
        </dict>
        </plist>
        """

        let plistObj = try PropertyListSerialization.propertyList(from: Data(xml.utf8), options: [], format: nil)
        let binaryData = try PropertyListSerialization.data(fromPropertyList: plistObj, format: .binary, options: 0)
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("st-browser-\(UUID().uuidString).plist")
        try binaryData.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let items = try SourcetreeImporter.loadItems(from: tempURL)
        #expect(items.count == 2)
        #expect(items[0].name == "DemoRepo")
        #expect(items[0].path == "/tmp/nonexistent/DemoRepo")
        #expect(items[0].groupName == "Work")
        #expect(items[1].name == "RootRepo")
        #expect(items[1].path == "/tmp/nonexistent/RootRepo")
        #expect(items[1].groupName == nil)
    }

    @Test func parsesRealSourcetreePlistWhenPresent() throws {
        guard SourcetreeImporter.canImport() else { return }
        let items = try SourcetreeImporter.loadItems()
        #expect(!items.isEmpty)
    }
}

@MainActor
struct AppStoreGroupingTests {
    @Test func movesAndReordersRepositoriesAcrossGroups() throws {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXStoreTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AppStore(persistence: RepoStorePersistence(baseDirectory: tempDir))
        let group = RepositoryGroup(name: "XCode", isExpanded: false, sortOrder: 0)
        store.groups = [group]

        let repoA = SavedRepository(name: "Alpha", path: "/tmp/a", groupId: nil, isPinned: true)
        let repoB = SavedRepository(name: "Beta", path: "/tmp/b", groupId: nil, isPinned: false)
        let repoC = SavedRepository(name: "Gamma", path: "/tmp/c", groupId: group.id, isPinned: false)
        store.repositories = [repoA, repoB, repoC]

        // Move pinned ungrouped repo into collapsed group -> unpins & auto-expands group
        store.moveRepository(repoA.id, toGroup: group.id, before: repoC.id, pin: false)
        #expect(store.groups[0].isExpanded == true)
        let movedA = store.repositories.first { $0.id == repoA.id }!
        #expect(movedA.groupId == group.id)
        #expect(movedA.isPinned == false)
        let idxA = store.repositories.firstIndex { $0.id == repoA.id }!
        let idxC = store.repositories.firstIndex { $0.id == repoC.id }!
        #expect(idxA < idxC)

        // Move back out to ungrouped
        store.moveRepository(repoA.id, toGroup: nil)
        #expect(store.repositories.first { $0.id == repoA.id }?.groupId == nil)
    }
}

struct LargeUntrackedDiffTests {
    @Test func truncatesLargeUntrackedFileFast() throws {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXLargeDiff-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let largeFile = tempDir.appendingPathComponent("huge.html")
        let content = (1...5000).map { "<div>line \($0) content payload</div>" }.joined(separator: "\n") + "\n"
        try content.write(to: largeFile, atomically: true, encoding: .utf8)

        let files = GitService.diffUntracked(at: tempDir.path, filePath: "huge.html")
        #expect(files.count == 1)
        #expect(files[0].isBinary == false)
        #expect(files[0].isTruncated == true)
        #expect(files[0].hunks.count == 1)
        #expect(files[0].hunks[0].lines.count == 4000)
    }
}

@MainActor
struct AppStoreThemeTests {
    @Test func switchesAndPersistsThemeModes() {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXThemeTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = RepoStorePersistence(baseDirectory: tempDir)
        let store = AppStore(persistence: persistence)

        store.setThemeMode(.dark)
        #expect(store.settings.themeMode == .dark)
        #expect(persistence.loadSettings().themeMode == .dark)

        store.toggleDarkMode()
        #expect(store.settings.themeMode == .light)
        #expect(persistence.loadSettings().themeMode == .light)

        store.toggleDarkMode()
        #expect(store.settings.themeMode == .dark)

        store.setThemeMode(.system)
        #expect(store.settings.themeMode == .system)
    }
}

@MainActor
struct AppStoreTabsTests {
    @Test func managesOpenTabsPinningMRUAndPersistence() {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXTabsTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = RepoStorePersistence(baseDirectory: tempDir)
        let store = AppStore(persistence: persistence)
        let r1 = SavedRepository(name: "Frontend", path: "/tmp/fe")
        let r2 = SavedRepository(name: "Backend", path: "/tmp/be")
        let r3 = SavedRepository(name: "Mobile", path: "/tmp/mob")
        store.repositories = [r1, r2, r3]

        // Opening repos builds open tabs & MRU stack
        store.openRepository(r1.id)
        store.openRepository(r2.id)
        store.openRepository(r3.id)
        #expect(store.openTabRepoIds == [r1.id, r2.id, r3.id])
        #expect(store.recentRepoIds.first == r3.id)

        // switchToPreviousRepository toggles between most recent 2 repos
        store.switchToPreviousRepository()
        #expect(store.selectedDestination == .repository(r2.id))
        store.switchToPreviousRepository()
        #expect(store.selectedDestination == .repository(r3.id))

        // Pinning moves r3 to front
        store.togglePinTab(r3.id)
        #expect(store.pinnedTabRepoIds.contains(r3.id))
        #expect(store.openTabRepoIds.first == r3.id)

        // Persistence round-trip restores open & pinned tabs
        let reloaded = AppStore(persistence: persistence)
        #expect(reloaded.openTabRepoIds == store.openTabRepoIds)
        #expect(reloaded.pinnedTabRepoIds == [r3.id])

        // Workspace model is cached per repo
        let m1 = store.workspaceModel(for: r1)
        let m1Again = store.workspaceModel(for: r1)
        #expect(m1 === m1Again)

        // closeOtherTabs keeps active + pinned tabs
        store.openRepository(r1.id)
        store.closeOtherTabs(keeping: r1.id)
        #expect(store.openTabRepoIds.contains(r3.id))
        #expect(store.openTabRepoIds.contains(r1.id))
        #expect(!store.openTabRepoIds.contains(r2.id))

        // closeTab selects remaining tab
        store.closeTab(r1.id)
        #expect(store.selectedDestination == .repository(r3.id))
    }
}

@MainActor
struct MultiWindowTabTransferTests {
    @Test func defaultsWorkspaceToHistoryTab() {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXDefaultTab-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AppStore(persistence: RepoStorePersistence(baseDirectory: tempDir))
        let repo = SavedRepository(name: "Demo", path: "/tmp/demo")
        let model = store.workspaceModel(for: repo)
        #expect(model.selectedTab == .history)
    }

    @Test func detachesTransfersReordersAndGuardsSecondaryWindowTabs() {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXMultiWin-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AppStore(persistence: RepoStorePersistence(baseDirectory: tempDir))
        let r1 = SavedRepository(name: "Alpha", path: "/tmp/alpha")
        let r2 = SavedRepository(name: "Beta", path: "/tmp/beta")
        let r3 = SavedRepository(name: "Gamma", path: "/tmp/gamma")
        store.repositories = [r1, r2, r3]

        let win1 = store.primarySession
        store.openRepository(r1.id, in: win1)
        store.openRepository(r2.id, in: win1)
        store.openRepository(r3.id, in: win1)
        let cachedR2 = store.workspaceModel(for: r2)

        // Reorder r3 before r1 inside Window 1
        store.reorderTab(r3.id, before: r1.id, in: win1)
        #expect(win1.openTabRepoIds == [r3.id, r1.id, r2.id])

        // Reorder r3 to end of unpinned group (before: nil)
        store.reorderTab(r3.id, before: nil, in: win1)
        #expect(win1.openTabRepoIds == [r1.id, r2.id, r3.id])

        // Respect pinned/unpinned group boundary when reordering to nil
        store.togglePinTab(r1.id, in: win1)
        #expect(win1.openTabRepoIds == [r1.id, r2.id, r3.id])
        store.togglePinTab(r2.id, in: win1)
        #expect(win1.openTabRepoIds == [r1.id, r2.id, r3.id])
        store.reorderTab(r1.id, before: nil, in: win1)
        #expect(win1.openTabRepoIds == [r2.id, r1.id, r3.id])
        // Unpin back so remaining assertions stay on unpinned tabs
        store.togglePinTab(r1.id, in: win1)
        store.togglePinTab(r2.id, in: win1)
        store.reorderTab(r1.id, before: r2.id, in: win1)
        store.reorderTab(r3.id, before: nil, in: win1)
        #expect(win1.openTabRepoIds == [r1.id, r2.id, r3.id])
        store.reorderTab(r3.id, before: r1.id, in: win1)
        #expect(win1.openTabRepoIds == [r3.id, r1.id, r2.id])

        // Tear off r2 into Window 2
        let win2Id = store.detachTabToNewWindow(r2.id, from: win1.id)
        #expect(win2Id != nil)
        guard let win2 = win2Id.flatMap({ store.session(for: $0) }) else { return }
        #expect(!win2.isPrimary)
        #expect(win2.openTabRepoIds == [r2.id])
        #expect(!win1.openTabRepoIds.contains(r2.id))
        // Shared workspace cache is preserved across windows
        #expect(store.workspaceModel(for: r2) === cachedR2)

        // Guard prevents detaching sole tab of secondary window
        #expect(store.detachTabToNewWindow(r2.id, from: win2.id) == nil)

        // Transfer r1 from Window 1 into Window 2
        store.transferTab(r1.id, from: win1.id, to: win2.id, before: r2.id)
        #expect(win2.openTabRepoIds == [r1.id, r2.id])
        #expect(!win1.openTabRepoIds.contains(r1.id))

        // Transfer duplicate r1 within Window 2 does not duplicate
        store.transferTab(r1.id, from: win2.id, to: win2.id, before: nil)
        #expect(win2.openTabRepoIds.filter { $0 == r1.id }.count == 1)

        // Payload codec round-trip
        let encoded = TabDragPayload.encode(sessionId: win1.id, repoId: r3.id)
        let decoded = TabDragPayload.decode(encoded)
        #expect(decoded?.sourceSessionId == win1.id)
        #expect(decoded?.repoId == r3.id)

        let sidebarDecoded = TabDragPayload.decode(r3.id.uuidString)
        #expect(sidebarDecoded?.sourceSessionId == nil)
        #expect(sidebarDecoded?.repoId == r3.id)
    }
}

@MainActor
struct AppLanguageSettingsTests {
    @Test func switchesPersistsAndDecodesLegacySettings() throws {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXLangTest-\(UUID().uuidString)", isDirectory: true)
        defer {
            L10n.current = .zhHans
            try? FileManager.default.removeItem(at: tempDir)
        }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let persistence = RepoStorePersistence(baseDirectory: tempDir)

        // Default language is Simplified Chinese
        let initialStore = AppStore(persistence: persistence)
        #expect(initialStore.settings.language == .zhHans)
        #expect(L10n.current == .zhHans)

        // Switch to English and verify persistence + L10n sync
        initialStore.setLanguage(.en)
        #expect(initialStore.settings.language == .en)
        #expect(L10n.current == .en)
        #expect(persistence.loadSettings().language == .en)

        // Switch back to Chinese and verify persistence + L10n sync
        initialStore.setLanguage(.zhHans)
        #expect(initialStore.settings.language == .zhHans)
        #expect(L10n.current == .zhHans)
        #expect(persistence.loadSettings().language == .zhHans)

        // Legacy settings.json without `language` field decodes cleanly without losing existing prefs
        let legacyJSON = """
        {
            "themeMode": "dark",
            "autoRefreshEnabled": false,
            "showCompactDashboard": true
        }
        """
        let settingsURL = tempDir.appendingPathComponent("settings.json")
        try Data(legacyJSON.utf8).write(to: settingsURL)

        let decodedLegacy = persistence.loadSettings()
        #expect(decodedLegacy.themeMode == .dark)
        #expect(decodedLegacy.autoRefreshEnabled == false)
        #expect(decodedLegacy.showCompactDashboard == true)
        #expect(decodedLegacy.language == .zhHans)

        // DateDisplay emits localized month and full date strings
        let sampleDate = Date(timeIntervalSince1970: 1_705_276_800) // 2024-01-15 UTC
        #expect(DateDisplay.monthLabel(from: sampleDate, language: .zhHans).contains("月"))
        #expect(DateDisplay.monthLabel(from: sampleDate, language: .en) == "Jan")
        #expect(DateDisplay.fullDateString(from: sampleDate, language: .zhHans).contains("年"))
        #expect(DateDisplay.fullDateString(from: sampleDate, language: .en).contains("2024"))
    }
}

@MainActor
struct RepoCustomIconTests {
    private func makeTestPNG(width: Int, height: Int, color: NSColor, at url: URL) throws {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            throw RepoIconError.encodingFailed
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        color.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw RepoIconError.encodingFailed
        }
        try data.write(to: url)
    }

    @Test func setsReplacesResetsAndCleansUpCustomRepositoryIcons() throws {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXIconTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = RepoStorePersistence(baseDirectory: tempDir)

        // Legacy repositories.json without `iconFileName` decodes cleanly with nil icon
        let repoId = UUID()
        let legacyCatalogJSON = """
        {
            "groups": [],
            "repositories": [
                {
                    "id": "\(repoId.uuidString)",
                    "name": "LegacyRepo",
                    "path": "/tmp/legacy-repo",
                    "accentIndex": 2,
                    "addedAt": "2024-01-15T00:00:00Z",
                    "isPinned": false
                }
            ]
        }
        """
        try Data(legacyCatalogJSON.utf8).write(to: tempDir.appendingPathComponent("repositories.json"))
        let store = AppStore(persistence: persistence)
        #expect(store.repositories.count == 1)
        #expect(store.repositories[0].iconFileName == nil)

        // Prepare cached workspace model to verify live sync
        let workspace = store.workspaceModel(for: store.repositories[0])
        #expect(workspace.repository.iconFileName == nil)

        // 1. Set large 512x384 icon -> resized to <= 256px max dimension and persisted
        let src1 = tempDir.appendingPathComponent("src1.png")
        try makeTestPNG(width: 512, height: 384, color: .systemBlue, at: src1)
        store.setRepositoryIcon(for: repoId, from: src1)

        let firstFileName = try #require(store.repositories[0].iconFileName)
        let firstPath = try #require(store.iconPath(for: store.repositories[0]))
        #expect(FileManager.default.fileExists(atPath: firstPath))
        #expect(workspace.repository.iconFileName == firstFileName)
        #expect(persistence.loadCatalog().repositories[0].iconFileName == firstFileName)

        let cachedImage = try #require(RepoIconCache.shared.image(for: firstPath))
        let rep = try #require(cachedImage.representations.first)
        #expect(max(rep.pixelsWide, rep.pixelsHigh) == 256)
        #expect(rep.pixelsWide == 256)
        #expect(rep.pixelsHigh == 192)

        // 2. Replace icon -> new filename created, old file removed
        let src2 = tempDir.appendingPathComponent("src2.png")
        try makeTestPNG(width: 128, height: 128, color: .systemOrange, at: src2)
        store.setRepositoryIcon(for: repoId, from: src2)

        let secondFileName = try #require(store.repositories[0].iconFileName)
        let secondPath = try #require(store.iconPath(for: store.repositories[0]))
        #expect(secondFileName != firstFileName)
        #expect(!FileManager.default.fileExists(atPath: firstPath))
        #expect(FileManager.default.fileExists(atPath: secondPath))
        #expect(workspace.repository.iconFileName == secondFileName)

        // 3. Reset icon -> clears iconFileName and deletes file
        store.resetRepositoryIcon(for: repoId)
        #expect(store.repositories[0].iconFileName == nil)
        #expect(workspace.repository.iconFileName == nil)
        #expect(!FileManager.default.fileExists(atPath: secondPath))

        // 4. Removing repository deletes custom icon file on disk
        store.setRepositoryIcon(for: repoId, from: src2)
        let thirdPath = try #require(store.iconPath(for: store.repositories[0]))
        #expect(FileManager.default.fileExists(atPath: thirdPath))
        store.removeRepository(repoId)
        #expect(!FileManager.default.fileExists(atPath: thirdPath))
    }
}

@MainActor
struct WorkspaceAutoRefreshTests {
    @Test func classifiesDirectoryWatcherPathsAccurately() {
        let root = "/tmp/sample-repo"
        let externalGitDir = "/tmp/main-repo/.git/worktrees/sample-repo"

        // Ignored noise files
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/.DS_Store",
            "\(root)/.git/index.lock",
            "\(root)/.git/HEAD.lock",
            "\(root)/.git/objects/ab/123456",
            "\(root)/.git/fsmonitor--daemon/cookies/1"
        ]).isEmpty)

        // Worktree files & index
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/Sources/App.swift"
        ]) == .worktree)
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/.git/index"
        ]) == .worktree)

        // Git metadata / refs
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/.git/HEAD"
        ]) == .gitMetadata)
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/.git/refs/heads/main"
        ]) == .gitMetadata)
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/.git/packed-refs"
        ]) == .gitMetadata)
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/.git/logs/HEAD"
        ]) == .gitMetadata)

        // External worktree gitDir
        #expect(DirectoryWatcher.classify(
            paths: ["\(externalGitDir)/refs/heads/feat"],
            gitDirPath: externalGitDir
        ) == .gitMetadata)
        #expect(DirectoryWatcher.classify(
            paths: ["\(externalGitDir)/index.lock"],
            gitDirPath: externalGitDir
        ).isEmpty)

        // Mixed paths merge cleanly into both flags
        #expect(DirectoryWatcher.classify(paths: [
            "\(root)/README.md",
            "\(root)/.git/refs/heads/main"
        ]) == [.worktree, .gitMetadata])
    }

    @Test func syncsExternalCommitAndPreservesSelectedCommit() async throws {
        let tempBase = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GitXAutoRefresh-\(UUID().uuidString)", isDirectory: true)
        let repoURL = tempBase.appendingPathComponent("repo", isDirectory: true)
        let storeURL = tempBase.appendingPathComponent("store", isDirectory: true)
        try FileManager.default.createDirectory(at: repoURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: storeURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempBase) }

        let repoPath = repoURL.path
        _ = try await GitRunner.shared.run(args: ["init", "-b", "main"], in: repoPath)
        _ = try await GitRunner.shared.run(args: ["config", "user.name", "Tester"], in: repoPath)
        _ = try await GitRunner.shared.run(args: ["config", "user.email", "tester@example.com"], in: repoPath)

        // Commit 1
        try "v1\n".write(to: repoURL.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        _ = try await GitRunner.shared.run(args: ["add", "file.txt"], in: repoPath)
        _ = try await GitRunner.shared.run(args: ["commit", "-m", "first commit"], in: repoPath)

        // Commit 2
        try "v2\n".write(to: repoURL.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        _ = try await GitRunner.shared.run(args: ["add", "file.txt"], in: repoPath)
        _ = try await GitRunner.shared.run(args: ["commit", "-m", "second commit"], in: repoPath)

        let persistence = RepoStorePersistence(baseDirectory: storeURL)
        let store = AppStore(persistence: persistence)
        let savedRepo = SavedRepository(name: "AutoRefreshRepo", path: repoPath)
        let model = RepositoryWorkspaceModel(repository: savedRepo, appStore: store)
        defer { model.stopWatching() }

        await model.loadInitial()
        #expect(model.commits.count == 2)
        #expect(GitService.resolveGitDirectory(at: repoPath)?.hasSuffix("/.git") == true)

        // Explicitly select the older first commit so we can verify selection preservation.
        let olderCommit = try #require(model.commits.last)
        #expect(olderCommit.subject == "first commit")
        model.selectCommit(olderCommit)
        #expect(model.selectedCommit?.hash == olderCommit.hash)

        // Simulate external terminal commit + new branch outside GitX.
        try "v3\n".write(to: repoURL.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        _ = try await GitRunner.shared.run(args: ["add", "file.txt"], in: repoPath)
        _ = try await GitRunner.shared.run(args: ["commit", "-m", "third external commit"], in: repoPath)
        _ = try await GitRunner.shared.run(args: ["branch", "feat/external"], in: repoPath)

        // Force sync detects external commit & branch while preserving selected commit.
        await model.syncIfStale(force: true)
        #expect(model.commits.count == 3)
        #expect(model.commits.first?.subject == "third external commit")
        #expect(model.branches.contains { $0.name == "feat/external" })
        #expect(model.selectedCommit?.hash == olderCommit.hash)

        // Immediate non-forced sync hits cooldown and keeps state intact.
        await model.syncIfStale(force: false, cooldown: 60)
        #expect(model.commits.count == 3)
        #expect(model.selectedCommit?.hash == olderCommit.hash)
    }
}
