import SwiftUI

struct ChangesView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var filePendingDiscard: GitFileChange?

    var body: some View {
        HSplitView {
            // Left: File status lists + Commit Composer
            VStack(spacing: 10) {
                // Toolbar
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField("过滤文件...", text: $model.fileFilterText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Button {
                        model.useTreeView.toggle()
                    } label: {
                        Image(systemName: model.useTreeView ? "list.bullet" : "folder")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(model.useTreeView ? "切换为平铺列表" : "切换为目录树视图")
                }

                // Staged & Unstaged sections
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // Staged
                        fileSection(
                            title: "已暂存 (Staged)",
                            files: model.stagedFiles,
                            staged: true,
                            accent: Color(hex: 0x10B981),
                            bulkTitle: "全部取消",
                            bulkAction: { Task { await model.unstageAll() } }
                        )

                        // Unstaged / Untracked / Conflicted
                        fileSection(
                            title: "未暂存 / 未跟踪",
                            files: model.unstagedFiles,
                            staged: false,
                            accent: Color(hex: 0xF06A4E),
                            bulkTitle: "全部暂存",
                            bulkAction: { Task { await model.stageAll() } }
                        )
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)

                // Commit Composer Card
                commitComposer
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.bottom, 14)
            .frame(minWidth: 280, idealWidth: 340, maxWidth: 460)

            // Right: Diff Viewer
            VStack(alignment: .leading, spacing: 0) {
                if let file = model.selectedFile {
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
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color(hex: 0x10B981).opacity(0.7))
                        Text(model.changes.isEmpty ? "工作区非常干净" : "在左侧选择文件查看 Diff")
                            .font(.system(size: 14, weight: .semibold))
                        Text(model.changes.isEmpty ? "当前没有未提交的本地修改" : "支持按代码块（Hunk）直接暂存、取消暂存或回滚")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassCard(cornerRadius: 18, padding: 20)
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .padding(.bottom, 14)
            .frame(minWidth: 420)
        }
        .confirmationDialog(
            "确认丢弃「\(filePendingDiscard?.fileName ?? "")」的改动？",
            isPresented: Binding(
                get: { filePendingDiscard != nil },
                set: { if !$0 { filePendingDiscard = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(filePendingDiscard?.isUntracked == true ? "移到废纸篓" : "确认丢弃改动", role: .destructive) {
                if let file = filePendingDiscard {
                    Task { await model.discardFile(file) }
                }
                filePendingDiscard = nil
            }
            Button("取消", role: .cancel) { filePendingDiscard = nil }
        } message: {
            Text(filePendingDiscard?.isUntracked == true ? "未跟踪的文件将被移动到系统废纸篓。" : "此操作将还原工作区中未暂存的修改，且无法撤销。")
        }
    }

    private func fileSection(
        title: String,
        files: [GitFileChange],
        staged: Bool,
        accent: Color,
        bulkTitle: String,
        bulkAction: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Circle().fill(accent).frame(width: 7, height: 7)
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("\(files.count)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(accent.opacity(0.14), in: Capsule())
                }
                Spacer()
                if !files.isEmpty {
                    Button(bulkTitle, action: bulkAction)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)

            if files.isEmpty {
                Text(staged ? "暂无已暂存文件" : "没有未暂存改动")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            } else if model.useTreeView {
                let nodes = FileTreeNode.buildTree(from: files, staged: staged)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(nodes) { node in
                        treeNodeView(node, staged: staged, depth: 0)
                    }
                }
            } else {
                VStack(spacing: 2) {
                    ForEach(files) { file in
                        fileRow(file, staged: staged)
                    }
                }
            }
        }
        .glassCard(cornerRadius: 14, padding: 10)
    }

    private func treeNodeView(_ node: FileTreeNode, staged: Bool, depth: Int) -> AnyView {
        if node.isDirectory {
            return AnyView(
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        Text(node.name)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, CGFloat(depth * 14 + 6))
                    .padding(.vertical, 3)

                    ForEach(node.children) { child in
                        treeNodeView(child, staged: staged, depth: depth + 1)
                    }
                }
            )
        } else if let change = node.change {
            return AnyView(
                fileRow(change, staged: staged, indent: CGFloat(depth * 14))
            )
        } else {
            return AnyView(EmptyView())
        }
    }

    private func fileRow(_ file: GitFileChange, staged: Bool, indent: CGFloat = 0) -> some View {
        let isSelected = model.selectedFile?.path == file.path && model.selectedFileIsStaged == staged
        let kind = file.displayKind(forStaged: staged)

        return HStack(spacing: 7) {
            Button {
                Task {
                    if staged {
                        await model.unstageFile(file)
                    } else {
                        await model.stageFile(file)
                    }
                }
            } label: {
                Image(systemName: staged ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13))
                    .foregroundStyle(staged ? Color(hex: 0x10B981) : .secondary)
            }
            .buttonStyle(.plain)
            .help(staged ? "取消暂存" : "暂存文件")

            Text(kind.label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(badgeColor(for: kind), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(file.fileName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if !file.directoryPath.isEmpty && !model.useTreeView {
                    Text(file.directoryPath)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }

            Spacer(minLength: 4)

            if !staged {
                Button {
                    filePendingDiscard = file
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .help(file.isUntracked ? "移到废纸篓" : "丢弃改动")
            }
        }
        .padding(.leading, indent + 6)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(GitXTheme.accentColor(for: model.repository.accentIndex).opacity(0.15))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectFile(file, staged: staged)
        }
        .contextMenu {
            Button(staged ? "取消暂存" : "暂存文件") {
                Task {
                    if staged { await model.unstageFile(file) } else { await model.stageFile(file) }
                }
            }
            if !staged {
                Button(file.isUntracked ? "移到废纸篓" : "丢弃改动", role: .destructive) {
                    filePendingDiscard = file
                }
            }
            Divider()
            Button("复制相对路径") {
                model.copyToClipboard(file.path, label: "已复制路径")
            }
        }
    }

    private var commitComposer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("提交说明")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await model.generateCommitMessageWithAI() }
                } label: {
                    HStack(spacing: 4) {
                        if model.isGeneratingAI {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(model.isGeneratingAI ? "生成中..." : "AI 生成")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: 0x8A63F2))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0x8A63F2).opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.isGeneratingAI)
                .help(store.settings.aiConfig.isEnabled ? "根据已暂存 Diff 生成提交信息" : "请先在设置中启用 AI 助手")
            }

            TextField("摘要（如 feat(ui): 优化仓库卡片状态）", text: $model.commitSummary)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .onSubmit {
                    if model.canCommit {
                        Task { await model.submitCommit() }
                    }
                }

            TextEditor(text: $model.commitBody)
                .font(.system(size: 11.5))
                .scrollContentBackground(.hidden)
                .frame(height: 54)
                .padding(6)
                .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            HStack(spacing: 12) {
                Toggle("Amend", isOn: Binding(
                    get: { model.isAmend },
                    set: { val in Task { await model.toggleAmend(val) } }
                ))
                .toggleStyle(.checkbox)
                .font(.system(size: 11))

                Toggle("提交后推送", isOn: $model.pushAfterCommit)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                Spacer()

                Button {
                    Task { await model.submitCommit() }
                } label: {
                    Text(model.isAmend ? "修补提交" : (model.pushAfterCommit ? "提交并推送" : "提交"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            model.canCommit
                                ? AnyShapeStyle(GitXTheme.accentGradient(for: model.repository.accentIndex))
                                : AnyShapeStyle(Color.secondary.opacity(0.35)),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .disabled(!model.canCommit)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .glassCard(cornerRadius: 14, padding: 12)
    }

    private func badgeColor(for kind: GitChangeKind) -> Color {
        switch kind {
        case .modified: return Color(hex: 0xF59E0B)
        case .added: return Color(hex: 0x10B981)
        case .deleted: return Color(hex: 0xEF4444)
        case .renamed, .copied: return Color(hex: 0x3B82F6)
        case .untracked: return Color(hex: 0x8B5CF6)
        case .unmerged: return Color(hex: 0xDC2626)
        }
    }
}
