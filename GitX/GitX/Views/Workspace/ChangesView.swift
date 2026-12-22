import SwiftUI

struct ChangesView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @State private var filePendingDiscard: GitFileChange?

    var body: some View {
        HSplitView {
            // Left: File status lists + isolated Commit Composer
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField(lang.t("过滤文件...", "Filter files..."), text: $model.fileFilterText)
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
                    .help(model.useTreeView ? lang.t("切换为平铺列表", "Switch to Flat List") : lang.t("切换为目录树视图", "Switch to Tree View"))
                }

                // Staged & Unstaged sections (virtualized LazyVStack)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        fileSection(
                            title: lang.t("已暂存 (Staged)", "Staged"),
                            files: model.stagedFiles,
                            treeRows: model.stagedTreeRows,
                            staged: true,
                            accent: Color(hex: 0x10B981),
                            bulkTitle: lang.t("全部取消", "Unstage All"),
                            bulkAction: { Task { await model.unstageAll() } }
                        )

                        fileSection(
                            title: lang.t("未暂存 / 未跟踪", "Unstaged / Untracked"),
                            files: model.unstagedFiles,
                            treeRows: model.unstagedTreeRows,
                            staged: false,
                            accent: Color(hex: 0xF06A4E),
                            bulkTitle: lang.t("全部暂存", "Stage All"),
                            bulkAction: { Task { await model.stageAll() } }
                        )
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)

                // Isolated subview so typing never re-renders file lists or DiffView
                CommitComposerView(model: model)
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.bottom, 14)
            .frame(minWidth: 280, idealWidth: 340, maxWidth: 460)

            // Right: Native Virtualized Diff Viewer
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
                        Text(model.changes.isEmpty ? lang.t("工作区非常干净", "Working Tree Is Clean") : lang.t("在左侧选择文件查看 Diff", "Select a file on the left to view diff"))
                            .font(.system(size: 14, weight: .semibold))
                        Text(model.changes.isEmpty ? lang.t("当前没有未提交的本地修改", "No uncommitted local changes") : lang.t("支持按代码块（Hunk）直接暂存、取消暂存或回滚", "Stage, unstage, or discard individual hunks"))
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
            lang.t("确认丢弃「\(filePendingDiscard?.fileName ?? "")」的改动？", "Discard changes in \"\(filePendingDiscard?.fileName ?? "")\"?"),
            isPresented: Binding(
                get: { filePendingDiscard != nil },
                set: { if !$0 { filePendingDiscard = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(filePendingDiscard?.isUntracked == true ? lang.t("移到废纸篓", "Move to Trash") : lang.t("确认丢弃改动", "Discard Changes"), role: .destructive) {
                if let file = filePendingDiscard {
                    Task { await model.discardFile(file) }
                }
                filePendingDiscard = nil
            }
            Button(lang.t("取消", "Cancel"), role: .cancel) { filePendingDiscard = nil }
        } message: {
            Text(filePendingDiscard?.isUntracked == true ? lang.t("未跟踪的文件将被移动到系统废纸篓。", "Untracked file will be moved to Trash.") : lang.t("此操作将还原工作区中未暂存的修改，且无法撤销。", "This will revert unstaged changes in the working tree and cannot be undone."))
        }
    }

    private func fileSection(
        title: String,
        files: [GitFileChange],
        treeRows: [FlatFileTreeRow],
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
                Text(staged ? lang.t("暂无已暂存文件", "No staged files") : lang.t("没有未暂存改动", "No unstaged changes"))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            } else if model.useTreeView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(treeRows) { row in
                        if row.isDirectory {
                            HStack(spacing: 5) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                Text(row.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.leading, CGFloat(row.depth * 14 + 6))
                            .padding(.vertical, 3)
                        } else if let change = row.change {
                            fileRow(change, staged: staged, indent: CGFloat(row.depth * 14))
                        }
                    }
                }
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(files) { file in
                        fileRow(file, staged: staged)
                    }
                }
            }
        }
        .glassCard(cornerRadius: 14, padding: 10)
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
            .help(staged ? lang.t("取消暂存", "Unstage") : lang.t("暂存文件", "Stage File"))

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
                .help(file.isUntracked ? lang.t("移到废纸篓", "Move to Trash") : lang.t("丢弃改动", "Discard Changes"))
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
            Button(staged ? lang.t("取消暂存", "Unstage") : lang.t("暂存文件", "Stage File")) {
                Task {
                    if staged { await model.unstageFile(file) } else { await model.stageFile(file) }
                }
            }
            if !staged {
                Button(file.isUntracked ? lang.t("移到废纸篓", "Move to Trash") : lang.t("丢弃改动", "Discard Changes"), role: .destructive) {
                    filePendingDiscard = file
                }
            }
            Divider()
            Button(lang.t("复制相对路径", "Copy Relative Path")) {
                model.copyToClipboard(file.path, label: lang.t("已复制路径", "Copied path"))
            }
        }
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

private struct CommitComposerView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lang.t("提交说明", "Commit Message"))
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
                        Text(model.isGeneratingAI ? lang.t("生成中...", "Generating...") : lang.t("AI 生成", "AI Generate"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: 0x8A63F2))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0x8A63F2).opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.isGeneratingAI)
                .help(store.settings.aiConfig.isEnabled ? lang.t("根据已暂存 Diff 生成提交信息", "Generate commit message from staged diff") : lang.t("请先在设置中启用 AI 助手", "Enable AI Assistant in Settings first"))
            }

            TextField(lang.t("摘要（如 feat(ui): 优化仓库卡片状态）", "Summary (e.g. feat(ui): refine repo card status)"), text: $model.commitSummary)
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

                Toggle(lang.t("提交后推送", "Push after commit"), isOn: $model.pushAfterCommit)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                Spacer()

                Button {
                    Task { await model.submitCommit() }
                } label: {
                    Text(model.isAmend ? lang.t("修补提交", "Amend") : (model.pushAfterCommit ? lang.t("提交并推送", "Commit & Push") : lang.t("提交", "Commit")))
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
}
