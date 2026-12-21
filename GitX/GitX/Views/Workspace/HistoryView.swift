import SwiftUI

struct HistoryView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.colorScheme) private var scheme
    @State private var resetTarget: (hash: String, mode: String, label: String)?

    private let rowHeight: CGFloat = 30
    private let laneSpacing: CGFloat = 14

    var body: some View {
        VStack(spacing: 10) {
            // Filter bar
            HStack(spacing: 10) {
                Picker("分支范围", selection: $model.historyAllBranches) {
                    Text("所有分支").tag(true)
                    Text("当前分支").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                .onChange(of: model.historyAllBranches) { _, _ in
                    Task { await model.loadHistory(reset: true) }
                }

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
    }

    private var maxLanesOverall: Int {
        min(8, max(2, model.graphRows.map(\.maxLaneCount).max() ?? 2))
    }

    private var graphColumnWidth: CGFloat {
        max(56, CGFloat(maxLanesOverall) * laneSpacing + 18)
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

            Text(DateDisplay.relativeString(from: row.commit.authorDate))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .frame(width: 84, alignment: .trailing)
                .padding(.trailing, 14)
        }
        .frame(height: rowHeight)
        .background(isSelected ? GitXTheme.accentColor(for: model.repository.accentIndex).opacity(0.14) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            Task { await model.selectCommit(row.commit) }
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

    private var commitDetailPane: some View {
        HSplitView {
            // Left: Metadata + Changed Files
            VStack(alignment: .leading, spacing: 10) {
                if let commit = model.selectedCommit {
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
                        VStack(spacing: 2) {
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
                                    Task { await model.selectCommitFile(file.path) }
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
