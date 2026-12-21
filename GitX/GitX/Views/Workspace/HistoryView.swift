import SwiftUI

struct HistoryView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.colorScheme) private var scheme
    @State private var resetTarget: (hash: String, mode: String, label: String)?

    private let rowHeight: CGFloat = 30
    private let laneSpacing: CGFloat = 14

    private enum BranchScopeOption: String, CaseIterable, Identifiable {
        case all = "所有分支"
        case current = "当前分支"
        var id: String { rawValue }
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
                    label: { $0.rawValue }
                )

                Toggle("显示远程", isOn: $model.historyIncludeRemotes)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .onChange(of: model.historyIncludeRemotes) { _, _ in
                        Task { await model.loadHistory(reset: true) }
                    }

                Toggle("拓扑排序", isOn: $model.historyTopoOrder)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .onChange(of: model.historyTopoOrder) { _, _ in
                        Task { await model.loadHistory(reset: true) }
                    }

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("搜索提交信息...", text: $model.historySearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 210)
                        .onSubmit {
                            Task { await model.loadHistory(reset: true) }
                        }
                    if !model.historySearchQuery.isEmpty {
                        Button {
                            model.historySearchQuery = ""
                            Task { await model.loadHistory(reset: true) }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(GitXTheme.cardSurface(scheme: scheme), in: Capsule())
                .overlay { Capsule().strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1) }
            }
            .padding(.horizontal, 16)

            VSplitView {
                // Top: Commit Graph Table
                VStack(spacing: 0) {
                    // Header row
                    HStack(spacing: 0) {
                        Text("图表")
                            .frame(width: graphColumnWidth, alignment: .leading)
                            .padding(.leading, 12)
                        Text("描述与分支")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("提交")
                            .frame(width: 78, alignment: .leading)
                        Text("作者")
                            .frame(width: 110, alignment: .leading)
                        Text("时间")
                            .frame(width: 84, alignment: .trailing)
                            .padding(.trailing, 14)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 7)
                    .background(GitXTheme.subtleFill(scheme: scheme))

                    Divider()

                    if model.isLoadingHistory && model.graphRows.isEmpty {
                        ProgressView("正在加载提交历史...")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.graphRows.isEmpty {
                        Text("没有找到匹配的提交记录")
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
                                            Text("加载更多提交...")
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
                .frame(minHeight: 220, idealHeight: 340)

                // Bottom: Commit Detail & File Diff
                commitDetailPane
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                    .frame(minHeight: 200)
            }
        }
        .confirmationDialog(
            "确认执行 \(resetTarget?.label ?? "")？",
            isPresented: Binding(
                get: { resetTarget != nil },
                set: { if !$0 { resetTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("确认重置", role: resetTarget?.mode == "--hard" ? .destructive : .none) {
                if let target = resetTarget {
                    Task { await model.resetToCommit(target.hash, mode: target.mode) }
                }
                resetTarget = nil
            }
            Button("取消", role: .cancel) { resetTarget = nil }
        } message: {
            Text(resetTarget?.mode == "--hard" ? "Hard Reset 会丢弃工作区与暂存区中的所有未提交改动！" : "将当前分支指针移动到目标提交。")
        }
        .task {
            await model.loadHistoryIfNeeded()
        }
    }

    private var graphColumnWidth: CGFloat {
        max(56, CGFloat(model.maxLanesOverall) * laneSpacing + 18)
    }

    private func commitRow(_ row: CommitGraphRow) -> some View {
        let isSelected = model.selectedCommit?.hash == row.commit.hash

        return HStack(spacing: 0) {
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
        .frame(height: rowHeight)
        .background(isSelected ? GitXTheme.accentColor(for: model.repository.accentIndex).opacity(0.14) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectCommit(row.commit)
        }
        .contextMenu {
            Button("复制 Commit Hash") {
                model.copyToClipboard(row.commit.hash, label: "已复制 \(row.commit.shortHash)")
            }
            Button("复制提交信息") {
                model.copyToClipboard(row.commit.subject, label: "已复制提交说明")
            }
            Divider()
            Button("从此提交创建分支...") {
                model.branchStartPoint = row.commit.hash
                model.showCreateBranchSheet = true
            }
            Button("从此提交创建标签...") {
                model.tagTargetHash = row.commit.hash
                model.showCreateTagSheet = true
            }
            Divider()
            Button("检出此提交 (Detached HEAD)") {
                Task { await model.checkoutBranch(row.commit.hash) }
            }
            Button("Cherry-pick 到当前分支") {
                Task { await model.cherryPick(row.commit.hash) }
            }
            Button("Revert 此提交") {
                Task { await model.revertCommit(row.commit.hash) }
            }
            Divider()
            Menu("重置当前分支到此提交 (Reset)") {
                Button("Soft (保留暂存区和工作区)") {
                    resetTarget = (row.commit.hash, "--soft", "Reset --soft")
                }
                Button("Mixed (保留工作区)") {
                    resetTarget = (row.commit.hash, "--mixed", "Reset --mixed")
                }
                Button("Hard (丢弃所有未提交改动)", role: .destructive) {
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
                StatusBadgePill(text: "工作区", icon: "pencil.line", tint: Color(hex: 0xF06A4E), filled: true)
                Text("未提交改动")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.primary)
                if stagedCount > 0 {
                    StatusBadgePill(text: "已暂存 \(stagedCount)", tint: Color(hex: 0x10B981))
                }
                if unstagedCount > 0 {
                    StatusBadgePill(text: "未暂存 \(unstagedCount)", tint: Color(hex: 0xF59E0B))
                }
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("WIP")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(hex: 0xF06A4E))
                .frame(width: 78, alignment: .leading)

            Text("当前本地")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)

            Text("实时")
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
                            Text(DateDisplay.compactDateTimeString(from: commit.authorDate))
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

                    Text("变更文件 (\(model.selectedCommitFiles.count))")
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
                    Text("选择上方任意提交查看详情")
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
                Text("未提交改动 (\(model.changes.count))")
                    .font(.system(size: 12.5, weight: .bold))
                Spacer()
                if !model.unstagedFiles.isEmpty {
                    Button("全部暂存") {
                        Task { await model.stageAll() }
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF06A4E))
                    .buttonStyle(.plain)
                }
                Button("完整视图") {
                    model.selectedTab = .changes
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(hex: 0x3B82F6))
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
            HStack(spacing: 6) {
                TextField("快捷提交摘要...", text: $model.commitSummary)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .onSubmit {
                        if model.canCommit {
                            Task { await model.submitCommit() }
                        }
                    }

                Button("提交") {
                    Task { await model.submitCommit() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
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
                StatusBadgePill(text: "已暂存", tint: Color(hex: 0x10B981))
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
