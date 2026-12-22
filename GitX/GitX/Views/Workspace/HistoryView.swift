import SwiftUI

struct HistoryView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @State private var resetTarget: (hash: String, mode: String, label: String)?

    private let rowHeight: CGFloat = 34
    private let laneSpacing: CGFloat = 14

    private enum BranchScopeOption: String, CaseIterable, Identifiable {
        case all = "所有分支"
        case current = "当前分支"
        var id: String { rawValue }
        func title(in lang: AppLanguage) -> String {
            switch self {
            case .all: return lang.t("所有分支", "All Branches")
            case .current: return lang.t("当前分支", "Current Branch")
            }
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            // Filter bar
            HStack(spacing: 10) {
                GlassPillSegmentedControl(
                    options: BranchScopeOption.allCases,
                    selection: Binding(
                        get: { model.historyAllBranches ? .all : .current },
                        set: { option in
                            let next = (option == .all)
                            if model.historyAllBranches != next {
                                model.historyAllBranches = next
                                Task { await model.loadHistory(reset: true) }
                            }
                        }
                    ),
                    label: { $0.title(in: lang) }
                )

                GlassFilterTogglePill(
                    title: lang.t("显示远程", "Show Remotes"),
                    icon: "cloud",
                    isOn: $model.historyIncludeRemotes
                )
                .onChange(of: model.historyIncludeRemotes) { _, _ in
                    Task { await model.loadHistory(reset: true) }
                }

                GlassFilterTogglePill(
                    title: lang.t("拓扑排序", "Topo Order"),
                    icon: "point.3.connected.trianglepath.dotted",
                    isOn: $model.historyTopoOrder
                )
                .onChange(of: model.historyTopoOrder) { _, _ in
                    Task { await model.loadHistory(reset: true) }
                }

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    TextField(lang.t("搜索提交信息...", "Search commit messages..."), text: $model.historySearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 230)
                        .onSubmit {
                            Task { await model.loadHistory(reset: true) }
                        }
                    if !model.historySearchQuery.isEmpty {
                        Button {
                            model.historySearchQuery = ""
                            Task { await model.loadHistory(reset: true) }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(GitXTheme.cardSurface(scheme: scheme), in: Capsule())
                .overlay { Capsule().strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1) }
            }
            .padding(.horizontal, 16)

            VSplitView {
                // Top: Commit Graph Table
                VStack(spacing: 0) {
                    // Header row
                    HStack(spacing: 0) {
                        Text(lang.t("图表", "Graph"))
                            .frame(width: graphColumnWidth, alignment: .leading)
                            .padding(.leading, 12)
                        Text(lang.t("描述与分支", "Description & Refs"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(lang.t("提交", "Commit"))
                            .frame(width: 78, alignment: .leading)
                        Text(lang.t("作者", "Author"))
                            .frame(width: 110, alignment: .leading)
                        Text(lang.t("时间", "Date"))
                            .frame(width: 84, alignment: .trailing)
                            .padding(.trailing, 14)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 7)
                    .background(GitXTheme.subtleFill(scheme: scheme))

                    Divider()

                    if model.isLoadingHistory && model.graphRows.isEmpty {
                        ProgressView(lang.t("正在加载提交历史...", "Loading commit history..."))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.graphRows.isEmpty {
                        Text(lang.t("没有找到匹配的提交记录", "No matching commits found"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                // Virtual top row for uncommitted workspace changes (no tab switch needed)
                                if !model.changes.isEmpty {
                                    uncommittedTopRow
                                    Divider().padding(.leading, graphColumnWidth + 12)
                                }

                                ForEach(model.graphRows) { row in
                                    commitRow(row)
                                }
                                if model.hasMoreCommits {
                                    Button {
                                        Task { await model.loadHistory(reset: false) }
                                    } label: {
                                        HStack(spacing: 6) {
                                            if model.isLoadingHistory {
                                                ProgressView().controlSize(.mini)
                                            }
                                            Text(lang.t("加载更多提交...", "Load More Commits..."))
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                        .padding(.vertical, 10)
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(GitXTheme.accentColor(for: model.repository.accentIndex))
                                }
                            }
                        }
                    }
                }
                .glassCard(cornerRadius: 16, padding: 0)
                .padding(.horizontal, 16)
                .frame(minHeight: 240, idealHeight: 360)

                // Bottom: Commit Detail & File Diff
                commitDetailPane
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                    .frame(minHeight: 220)
            }
        }
        .confirmationDialog(
            lang.t("确认执行 \(resetTarget?.label ?? "")？", "Confirm \(resetTarget?.label ?? "")?"),
            isPresented: Binding(
                get: { resetTarget != nil },
                set: { if !$0 { resetTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(lang.t("确认重置", "Confirm Reset"), role: resetTarget?.mode == "--hard" ? .destructive : .none) {
                if let target = resetTarget {
                    Task { await model.resetToCommit(target.hash, mode: target.mode) }
                }
                resetTarget = nil
            }
            Button(lang.t("取消", "Cancel"), role: .cancel) { resetTarget = nil }
        } message: {
            Text(resetTarget?.mode == "--hard" ? lang.t("Hard Reset 会丢弃工作区与暂存区中的所有未提交改动！", "Hard reset discards all uncommitted changes in the working tree and index!") : lang.t("将当前分支指针移动到目标提交。", "Move the current branch pointer to the target commit."))
        }
        .task {
            await model.loadHistoryIfNeeded()
        }
        .task(id: model.repository.id) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { break }
                if NSApp?.isActive != false && !model.commits.isEmpty {
                    model.rebuildLocalizedRelativeDates(for: lang)
                }
            }
        }
    }

    private var graphColumnWidth: CGFloat {
        max(56, CGFloat(model.maxLanesOverall) * laneSpacing + 18)
    }

    private func commitRow(_ row: CommitGraphRow) -> some View {
        let isSelected = model.selectedCommit?.hash == row.commit.hash

        return HistoryCommitRowHoverWrapper(
            isSelected: isSelected,
            accentColor: GitXTheme.accentColor(for: model.repository.accentIndex)
        ) {
            HStack(spacing: 0) {
            // Graph Canvas
            Canvas { context, size in
                let midY = size.height / 2
                func xFor(_ lane: Int) -> CGFloat {
                    10 + CGFloat(lane) * laneSpacing
                }

                // Pass-through vertical lines
                for edge in row.passThroughEdges {
                    let x = xFor(edge.fromLane)
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    context.stroke(path, with: .color(GitXTheme.graphLaneColor(edge.colorIndex)), lineWidth: 2)
                }

                // Incoming curves (top -> node)
                for edge in row.incomingEdges {
                    let fromX = xFor(edge.fromLane)
                    let toX = xFor(edge.toLane)
                    var path = Path()
                    path.move(to: CGPoint(x: fromX, y: 0))
                    if edge.fromLane == edge.toLane {
                        path.addLine(to: CGPoint(x: toX, y: midY))
                    } else {
                        path.addCurve(
                            to: CGPoint(x: toX, y: midY),
                            control1: CGPoint(x: fromX, y: midY * 0.55),
                            control2: CGPoint(x: toX, y: midY * 0.45)
                        )
                    }
                    context.stroke(path, with: .color(GitXTheme.graphLaneColor(edge.colorIndex)), lineWidth: 2)
                }

                // Outgoing curves (node -> bottom)
                for edge in row.outgoingEdges {
                    let fromX = xFor(edge.fromLane)
                    let toX = xFor(edge.toLane)
                    var path = Path()
                    path.move(to: CGPoint(x: fromX, y: midY))
                    if edge.fromLane == edge.toLane {
                        path.addLine(to: CGPoint(x: toX, y: size.height))
                    } else {
                        path.addCurve(
                            to: CGPoint(x: toX, y: size.height),
                            control1: CGPoint(x: fromX, y: midY + (size.height - midY) * 0.45),
                            control2: CGPoint(x: toX, y: midY + (size.height - midY) * 0.55)
                        )
                    }
                    context.stroke(path, with: .color(GitXTheme.graphLaneColor(edge.colorIndex)), lineWidth: 2)
                }

                // Commit Node Dot
                let cx = xFor(row.lane)
                let dotRadius: CGFloat = row.commit.refs.isEmpty ? 3.6 : 4.8
                let dotRect = CGRect(x: cx - dotRadius, y: midY - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
                context.fill(Path(ellipseIn: dotRect), with: .color(GitXTheme.graphLaneColor(row.colorIndex)))
                if !row.commit.refs.isEmpty || row.commit.isMerge {
                    context.stroke(Path(ellipseIn: dotRect), with: .color(scheme == .dark ? Color(hex: 0x181B24) : .white), lineWidth: 1.5)
                }
            }
            .frame(width: graphColumnWidth, height: rowHeight)
            .padding(.leading, 12)

            // Refs + Subject
            HStack(spacing: 5) {
                ForEach(row.commit.refs.prefix(4)) { ref in
                    refBadge(ref)
                }
                Text(row.commit.subject)
                    .font(.system(size: 12, weight: row.commit.refs.contains(where: { $0.kind == .head }) ? .bold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(row.commit.shortHash)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 78, alignment: .leading)

            Text(row.commit.authorName)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 110, alignment: .leading)

            Text(model.relativeDate(for: row.commit))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .frame(width: 84, alignment: .trailing)
                .padding(.trailing, 14)
        }
        }
        .frame(height: rowHeight)
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectCommit(row.commit)
        }
        .contextMenu {
            Button(lang.t("复制 Commit Hash", "Copy Commit Hash")) {
                model.copyToClipboard(row.commit.hash, label: lang.t("已复制 \(row.commit.shortHash)", "Copied \(row.commit.shortHash)"))
            }
            Button(lang.t("复制提交信息", "Copy Commit Message")) {
                model.copyToClipboard(row.commit.subject, label: lang.t("已复制提交说明", "Copied commit message"))
            }
            Divider()
            Button(lang.t("从此提交创建分支...", "Create Branch from Commit...")) {
                model.branchStartPoint = row.commit.hash
                model.showCreateBranchSheet = true
            }
            Button(lang.t("从此提交创建标签...", "Create Tag from Commit...")) {
                model.tagTargetHash = row.commit.hash
                model.showCreateTagSheet = true
            }
            Divider()
            Button(lang.t("检出此提交 (Detached HEAD)", "Checkout Commit (Detached HEAD)")) {
                Task { await model.checkoutBranch(row.commit.hash) }
            }
            Button(lang.t("Cherry-pick 到当前分支", "Cherry-pick to Current Branch")) {
                Task { await model.cherryPick(row.commit.hash) }
            }
            Button(lang.t("Revert 此提交", "Revert Commit")) {
                Task { await model.revertCommit(row.commit.hash) }
            }
            Divider()
            Menu(lang.t("重置当前分支到此提交 (Reset)", "Reset Current Branch to Commit")) {
                Button(lang.t("Soft (保留暂存区和工作区)", "Soft (keep index and working tree)")) {
                    resetTarget = (row.commit.hash, "--soft", "Reset --soft")
                }
                Button(lang.t("Mixed (保留工作区)", "Mixed (keep working tree)")) {
                    resetTarget = (row.commit.hash, "--mixed", "Reset --mixed")
                }
                Button(lang.t("Hard (丢弃所有未提交改动)", "Hard (discard all uncommitted changes)"), role: .destructive) {
                    resetTarget = (row.commit.hash, "--hard", "Reset --hard")
                }
            }
        }
    }

    private func refBadge(_ ref: GitRef) -> some View {
        let color: Color
        let icon: String
        switch ref.kind {
        case .head:
            color = Color(hex: 0x2563EB)
            icon = "location.fill"
        case .localBranch:
            color = Color(hex: 0x10B981)
            icon = "arrow.triangle.branch"
        case .remoteBranch:
            color = Color(hex: 0x8B5CF6)
            icon = "cloud"
        case .tag:
            color = Color(hex: 0xF59E0B)
            icon = "tag.fill"
        }
        return HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .bold))
            Text(ref.name)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(ref.kind == .head ? .white : color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(ref.kind == .head ? color : color.opacity(0.14), in: Capsule())
    }

    private var uncommittedTopRow: some View {
        let isSelected = model.isSelectingUncommittedInHistory
        let stagedCount = model.stagedFiles.count
        let unstagedCount = model.unstagedFiles.count

        return HStack(spacing: 0) {
            Canvas { context, size in
                let midY = size.height / 2
                let cx: CGFloat = 10
                var line = Path()
                line.move(to: CGPoint(x: cx, y: midY))
                line.addLine(to: CGPoint(x: cx, y: size.height))
                context.stroke(line, with: .color(Color(hex: 0xF06A4E).opacity(0.65)), style: StrokeStyle(lineWidth: 2, dash: [3, 2]))

                let r: CGFloat = 4.6
                let dotRect = CGRect(x: cx - r, y: midY - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: dotRect), with: .color(scheme == .dark ? Color(hex: 0x161A24) : .white))
                context.stroke(Path(ellipseIn: dotRect), with: .color(Color(hex: 0xF06A4E)), style: StrokeStyle(lineWidth: 1.8, dash: [2.5, 1.8]))
            }
            .frame(width: graphColumnWidth, height: rowHeight + 2)
            .padding(.leading, 12)

            HStack(spacing: 6) {
                StatusBadgePill(text: lang.t("工作区", "Workspace"), icon: "pencil.line", tint: Color(hex: 0xF06A4E), filled: true)
                Text(lang.t("未提交改动", "Uncommitted Changes"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.primary)
                if stagedCount > 0 {
                    StatusBadgePill(text: lang.t("已暂存 \(stagedCount)", "Staged \(stagedCount)"), tint: Color(hex: 0x10B981))
                }
                if unstagedCount > 0 {
                    StatusBadgePill(text: lang.t("未暂存 \(unstagedCount)", "Unstaged \(unstagedCount)"), tint: Color(hex: 0xF59E0B))
                }
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("WIP")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(hex: 0xF06A4E))
                .frame(width: 78, alignment: .leading)

            Text(lang.t("当前本地", "Local"))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)

            Text(lang.t("实时", "Live"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(hex: 0xF06A4E))
                .frame(width: 84, alignment: .trailing)
                .padding(.trailing, 14)
        }
        .frame(height: rowHeight + 2)
        .background(isSelected ? Color(hex: 0xF06A4E).opacity(scheme == .dark ? 0.20 : 0.12) : Color(hex: 0xF06A4E).opacity(scheme == .dark ? 0.08 : 0.04))
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectUncommittedInHistory()
        }
    }

    private var commitDetailPane: some View {
        HSplitView {
            // Left: Either inline Uncommitted Changes + Quick Commit OR Commit Metadata + Changed Files
            VStack(alignment: .leading, spacing: 10) {
                if model.isSelectingUncommittedInHistory {
                    inlineUncommittedPane
                } else if let commit = model.selectedCommit {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(commit.subject)
                            .font(.system(size: 13.5, weight: .bold))
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Text(commit.shortHash)
                                .font(.system(size: 10.5, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(GitXTheme.subtleFill(scheme: scheme), in: Capsule())
                            Text(commit.authorName)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text(DateDisplay.compactDateTimeString(from: commit.authorDate, language: lang))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                        }
                        if !commit.body.isEmpty {
                            Text(commit.body)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                                .padding(.top, 2)
                        }
                    }

                    Divider()

                    Text(lang.t("变更文件 (\(model.selectedCommitFiles.count))", "Changed Files (\(model.selectedCommitFiles.count))"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(model.selectedCommitFiles) { file in
                                let isSelected = model.selectedCommitFilePath == file.path
                                HStack(spacing: 6) {
                                    Text(file.status)
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(file.status == "A" ? Color(hex: 0x10B981) : (file.status == "D" ? Color(hex: 0xEF4444) : Color(hex: 0xF59E0B)))
                                        .frame(width: 14)
                                    Text(file.path)
                                        .font(.system(size: 11.5))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer()
                                    if file.additions > 0 {
                                        Text("+\(file.additions)")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(Color(hex: 0x10B981))
                                    }
                                    if file.deletions > 0 {
                                        Text("-\(file.deletions)")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(Color(hex: 0xEF4444))
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(isSelected ? GitXTheme.accentColor(for: model.repository.accentIndex).opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    model.selectCommitFile(file.path)
                                }
                            }
                        }
                    }
                } else {
                    Text(lang.t("选择上方任意提交查看详情", "Select a commit above to inspect details"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .glassCard(cornerRadius: 16, padding: 12)
            .frame(minWidth: 280, idealWidth: 340, maxWidth: 480)

            // Right: Diff
            if model.isSelectingUncommittedInHistory, let file = model.selectedFile {
                DiffView(
                    files: model.activeDiffFiles,
                    isLoading: model.isLoadingDiff,
                    headerTitle: file.path,
                    mode: model.selectedFileIsStaged ? .staged : (file.isUntracked ? .readOnly : .unstaged),
                    onStageHunk: { diffFile, hunk in
                        Task { await model.stageHunk(file: diffFile, hunk: hunk) }
                    },
                    onUnstageHunk: { diffFile, hunk in
                        Task { await model.unstageHunk(file: diffFile, hunk: hunk) }
                    },
                    onDiscardHunk: { diffFile, hunk in
                        Task { await model.discardHunk(file: diffFile, hunk: hunk) }
                    }
                )
                .padding(.leading, 8)
                .frame(minWidth: 400)
            } else {
                DiffView(
                    files: model.selectedCommitDiffFiles,
                    headerTitle: model.selectedCommitFilePath,
                    mode: .readOnly
                )
                .padding(.leading, 8)
                .frame(minWidth: 400)
            }
        }
    }

    private var inlineUncommittedPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lang.t("未提交改动 (\(model.changes.count))", "Uncommitted Changes (\(model.changes.count))"))
                    .font(.system(size: 12.5, weight: .bold))
                Spacer()
                if !model.unstagedFiles.isEmpty {
                    Button(lang.t("全部暂存", "Stage All")) {
                        Task { await model.stageAll() }
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF06A4E))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: 0xF06A4E).opacity(0.12), in: Capsule())
                    .buttonStyle(.plain)
                }
                Button(lang.t("完整视图", "Full View")) {
                    model.selectedTab = .changes
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(hex: 0x3B82F6))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(hex: 0x3B82F6).opacity(0.12), in: Capsule())
                .buttonStyle(.plain)
            }

            Divider()

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.stagedFiles) { file in
                        inlineChangeRow(file, staged: true)
                    }
                    ForEach(model.unstagedFiles) { file in
                        inlineChangeRow(file, staged: false)
                    }
                }
            }

            Divider()

            // Quick single-line commit bar right inside History
            HStack(spacing: 7) {
                TextField(lang.t("快捷提交摘要...", "Quick commit summary..."), text: $model.commitSummary)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                    }
                    .onSubmit {
                        if model.canCommit {
                            Task { await model.submitCommit() }
                        }
                    }

                Button(lang.t("提交", "Commit")) {
                    Task { await model.submitCommit() }
                }
                .buttonStyle(GlassPrimaryButtonStyle(accentIndex: model.repository.accentIndex, size: .compact))
                .disabled(!model.canCommit)
            }
        }
    }

    private func inlineChangeRow(_ file: GitFileChange, staged: Bool) -> some View {
        let isSelected = model.selectedFile?.path == file.path && model.selectedFileIsStaged == staged
        return HStack(spacing: 6) {
            Button {
                Task {
                    if staged { await model.unstageFile(file) } else { await model.stageFile(file) }
                }
            } label: {
                Image(systemName: staged ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12))
                    .foregroundStyle(staged ? Color(hex: 0x10B981) : .secondary)
            }
            .buttonStyle(.plain)

            Text(file.path)
                .font(.system(size: 11.5))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if staged {
                StatusBadgePill(text: lang.t("已暂存", "Staged"), tint: Color(hex: 0x10B981))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(isSelected ? Color(hex: 0xF06A4E).opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectFile(file, staged: staged)
        }
    }
}

private struct HistoryCommitRowHoverWrapper<Content: View>: View {
    let isSelected: Bool
    let accentColor: Color
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var scheme
    @State private var isHovered = false

    var body: some View {
        content
            .background(
                isSelected
                    ? accentColor.opacity(0.14)
                    : (isHovered ? GitXTheme.subtleFill(scheme: scheme).opacity(0.7) : Color.clear)
            )
            .onHover { isHovered = $0 }
    }
}
