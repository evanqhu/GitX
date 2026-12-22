import SwiftUI

struct ChangesView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @State private var filePendingDiscard: GitFileChange?
    @State private var sectionPendingDiscard: ChangeListSection?
    @State private var confirmDiscardUnversioned = false
    @State private var hoveredDropListId: UUID?
    @State private var hoveredDropUnversioned = false

    private var isChangeListMode: Bool {
        model.changesViewMode == .changelists
    }

    var body: some View {
        HSplitView {
            // Left: Mode switcher + Filter + File lists + isolated Commit Composer
            VStack(spacing: 10) {
                GlassPillSegmentedControl(
                    options: ChangesViewMode.allCases,
                    selection: Binding(
                        get: { model.changesViewMode },
                        set: { newMode in
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                model.setChangesViewMode(newMode)
                            }
                        }
                    ),
                    label: { $0.title(in: lang) },
                    icon: { $0.icon },
                    fullWidth: true
                )

                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        TextField(lang.t("过滤文件...", "Filter files..."), text: $model.fileFilterText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(GitXTheme.cardSurface(scheme: scheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                    }

                    Button {
                        model.setUseTreeView(!model.useTreeView)
                    } label: {
                        Image(systemName: model.useTreeView ? "list.bullet" : "folder.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(model.useTreeView ? GitXTheme.accentColor(for: model.repository.accentIndex) : .secondary)
                            .frame(width: 30, height: 30)
                            .background(
                                model.useTreeView
                                    ? GitXTheme.accentColor(for: model.repository.accentIndex).opacity(scheme == .dark ? 0.20 : 0.12)
                                    : GitXTheme.cardSurface(scheme: scheme),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        model.useTreeView
                                            ? GitXTheme.accentColor(for: model.repository.accentIndex).opacity(0.35)
                                            : GitXTheme.cardBorder(scheme: scheme),
                                        lineWidth: 1
                                    )
                            }
                    }
                    .buttonStyle(.plain)
                    .help(model.useTreeView ? lang.t("切换为平铺列表", "Switch to Flat List") : lang.t("切换为目录树视图", "Switch to Tree View"))

                    if isChangeListMode {
                        Button {
                            model.moveAfterCreatePaths = []
                            model.showCreateChangeListSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(GitXTheme.accentColor(for: model.repository.accentIndex))
                                .frame(width: 30, height: 30)
                                .background(GitXTheme.cardSurface(scheme: scheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                                }
                        }
                        .buttonStyle(.plain)
                        .help(lang.t("新建变更列表", "New Changelist"))
                    }
                }

                // File sections (virtualized LazyVStack) + right-clickable blank area below
                GeometryReader { scrollGeo in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            LazyVStack(alignment: .leading, spacing: 12) {
                                if isChangeListMode {
                                    ForEach(model.changeListSections) { section in
                                        changeListCard(section)
                                    }
                                    if !model.allUnversionedFiles.isEmpty || hoveredDropUnversioned {
                                        unversionedFilesCard
                                    }
                                } else {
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
                            }
                            .padding(.vertical, 2)

                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .contextMenu {
                                    changesBlankAreaMenuItems
                                }
                        }
                        .frame(minHeight: max(0, scrollGeo.size.height), alignment: .top)
                    }
                }
                .frame(maxHeight: .infinity)

                // Isolated subview so typing never re-renders file lists or DiffView
                CommitComposerView(model: model)
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.bottom, 14)
            .frame(minWidth: 310, idealWidth: 365, maxWidth: 490)

            // Right: Native Virtualized Diff Viewer
            VStack(alignment: .leading, spacing: 0) {
                if let file = model.selectedFile {
                    DiffView(
                        files: model.activeDiffFiles,
                        isLoading: model.isLoadingDiff,
                        headerTitle: file.path,
                        mode: isChangeListMode ? .readOnly : (model.selectedFileIsStaged ? .staged : (file.isUntracked ? .readOnly : .unstaged)),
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
                        Text(
                            model.changes.isEmpty
                                ? lang.t("当前没有未提交的本地修改", "No uncommitted local changes")
                                : (isChangeListMode
                                    ? lang.t("可拖拽文件在不同变更列表间归类，勾选后直接提交", "Drag files between changelists and check to commit")
                                    : lang.t("支持按代码块（Hunk）直接暂存、取消暂存或回滚", "Stage, unstage, or discard individual hunks"))
                        )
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
        .confirmationDialog(
            lang.t(
                "确认丢弃变更列表「\(sectionPendingDiscard?.list.displayName(in: lang) ?? "")」中的 \(sectionPendingDiscard?.allActiveFiles.count ?? 0) 个文件改动？",
                "Discard changes for \(sectionPendingDiscard?.allActiveFiles.count ?? 0) file(s) in \"\(sectionPendingDiscard?.list.displayName(in: lang) ?? "")\"?"
            ),
            isPresented: Binding(
                get: { sectionPendingDiscard != nil },
                set: { if !$0 { sectionPendingDiscard = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(lang.t("确认丢弃全部改动", "Discard All Changes"), role: .destructive) {
                if let section = sectionPendingDiscard {
                    Task { await model.discardChangeList(section) }
                }
                sectionPendingDiscard = nil
            }
            Button(lang.t("取消", "Cancel"), role: .cancel) { sectionPendingDiscard = nil }
        } message: {
            Text(lang.t("已跟踪文件的修改将被还原，未跟踪文件将被移至系统废纸篓，此操作无法撤销。", "Tracked modifications will be reverted and untracked files will be moved to Trash. This cannot be undone."))
        }
        .confirmationDialog(
            lang.t(
                "确认将 \(model.allUnversionedFiles.count) 个未版本控制文件移至废纸篓？",
                "Move \(model.allUnversionedFiles.count) unversioned file(s) to Trash?"
            ),
            isPresented: $confirmDiscardUnversioned,
            titleVisibility: .visible
        ) {
            Button(lang.t("全部移至废纸篓", "Move All to Trash"), role: .destructive) {
                Task { await model.discardUnversionedFiles() }
            }
            Button(lang.t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(lang.t("这些新增且未被 Git 跟踪的文件将被移动到系统废纸篓。", "These newly added untracked files will be moved to Trash."))
        }
    }

    // MARK: - Blank Area Context Menu

    @ViewBuilder
    private var changesBlankAreaMenuItems: some View {
        if isChangeListMode {
            Button {
                model.moveAfterCreatePaths = []
                model.showCreateChangeListSheet = true
            } label: {
                Label(lang.t("新建更改列表...", "New Changelist..."), systemImage: "plus")
            }

            Divider()

            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    model.setAllChangeListsCollapsed(false)
                }
            } label: {
                Label(lang.t("展开全部分组", "Expand All Changelists"), systemImage: "rectangle.expand.vertical")
            }

            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    model.setAllChangeListsCollapsed(true)
                }
            } label: {
                Label(lang.t("折叠全部分组", "Collapse All Changelists"), systemImage: "rectangle.compress.vertical")
            }

            Divider()
        }

        Button {
            Task { await model.refreshStatusAndChanges() }
        } label: {
            Label(lang.t("刷新", "Refresh"), systemImage: "arrow.clockwise")
        }
    }

    // MARK: - Changelist Mode Card

    private func changeListCard(_ section: ChangeListSection) -> some View {
        let list = section.list
        let accent = GitXTheme.accentColor(for: list.accentIndex)
        let isDropTargeted = hoveredDropListId == list.id
        let checkState = model.checkState(for: section)
        let displayName = list.displayName(in: lang)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        model.toggleChangeListCollapsed(id: list.id)
                    }
                } label: {
                    Image(systemName: list.isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if list.isExcludedFromCommit {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF29F3D))
                        .frame(width: 15, height: 15)
                        .help(lang.t("不提交保护已开启：此列表中的文件不会随提交带入", "Protected from commit: files in this list are excluded"))
                } else {
                    Button {
                        model.toggleChangeListCommitSelection(section)
                    } label: {
                        Image(systemName: checkSymbol(for: checkState))
                            .font(.system(size: 13))
                            .foregroundStyle(checkState == .none ? .secondary : accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(section.allActiveFiles.isEmpty)
                    .help(checkState == .all ? lang.t("取消勾选此列表", "Uncheck changelist") : lang.t("勾选此列表全部文件", "Check all files in changelist"))
                }

                Circle()
                    .fill(accent)
                    .frame(width: 7, height: 7)

                Text(displayName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(lang.t("\(section.files.count) 个文件", "\(section.files.count) file(s)"))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 1.5)
                    .background(accent.opacity(0.13), in: Capsule())

                if list.isActive {
                    Text(lang.t("激活", "Active"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(accent.opacity(scheme == .dark ? 0.22 : 0.12), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(accent.opacity(0.32), lineWidth: 0.75)
                        }
                }

                if list.isExcludedFromCommit {
                    Text(lang.t("不提交", "Protected"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF29F3D))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color(hex: 0xF29F3D).opacity(scheme == .dark ? 0.20 : 0.12), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(Color(hex: 0xF29F3D).opacity(0.35), lineWidth: 0.75)
                        }
                }

                Spacer(minLength: 4)

                Menu {
                    changeListMenuItems(for: section)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(GitXTheme.subtleFill(scheme: scheme), in: Circle())
                        .contentShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(lang.t("变更列表操作", "Changelist Actions"))
            }
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
            .contextMenu {
                changeListMenuItems(for: section)
            }

            if !list.isCollapsed {
                if section.files.isEmpty {
                    let emptyText: String = {
                        if list.isExcludedFromCommit && section.rememberedCleanCount > 0 {
                            return lang.t(
                                "当前无改动，已记住 \(section.rememberedCleanCount) 个保护路径",
                                "No changes now · \(section.rememberedCleanCount) protected path(s) remembered"
                            )
                        }
                        if !model.fileFilterText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !section.allActiveFiles.isEmpty {
                            return lang.t("无匹配筛选条件的文件", "No files match filter")
                        }
                        return lang.t("拖入文件以归类到此变更列表", "Drag files here to group them")
                    }()
                    Text(emptyText)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                        .contextMenu {
                            changeListMenuItems(for: section)
                        }
                } else if model.useTreeView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(section.treeRows) { row in
                            if row.isDirectory {
                                treeDirectoryRow(
                                    row,
                                    accent: accent,
                                    isProtected: list.isExcludedFromCommit,
                                    showCheckbox: true,
                                    otherLists: model.changeListState.lists.filter { $0.id != list.id },
                                    includeMoveToUnversioned: false
                                )
                            } else if let change = row.change {
                                changeListFileRow(change, in: list, indent: CGFloat(row.depth * 14))
                            }
                        }
                    }
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(section.files) { file in
                            changeListFileRow(file, in: list)
                        }
                    }
                }
            }
        }
        .glassCard(cornerRadius: 14, padding: 10)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(accent, lineWidth: 1.8)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(accent.opacity(scheme == .dark ? 0.12 : 0.08))
                    )
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: String.self) { droppedPaths, _ in
            guard !droppedPaths.isEmpty else { return false }
            model.moveFiles(droppedPaths, to: list.id)
            return true
        } isTargeted: { targeted in
            withAnimation(.easeOut(duration: 0.15)) {
                if targeted {
                    hoveredDropListId = list.id
                } else if hoveredDropListId == list.id {
                    hoveredDropListId = nil
                }
            }
        }
    }

    @ViewBuilder
    private func changeListMenuItems(for section: ChangeListSection) -> some View {
        let list = section.list
        let otherLists = model.changeListState.lists.filter { $0.id != list.id }
        let activePaths = section.allActiveFiles.map(\.path)

        if !list.isExcludedFromCommit {
            Button {
                model.selectOnlyChangeListForCommit(section, focusComposer: true)
            } label: {
                Label(lang.t("只提交此分组...", "Commit This Changelist Only..."), systemImage: "checkmark.circle")
            }
            .disabled(section.allActiveFiles.isEmpty)
        }

        if !section.allActiveFiles.isEmpty {
            Button(role: .destructive) {
                sectionPendingDiscard = section
            } label: {
                Label(lang.t("回滚此分组改动...", "Rollback Changes..."), systemImage: "arrow.uturn.backward")
            }

            Menu {
                ForEach(otherLists) { target in
                    Button {
                        model.moveFiles(activePaths, to: target.id)
                    } label: {
                        Label(
                            target.displayName(in: lang),
                            systemImage: target.isExcludedFromCommit ? "lock.fill" : "list.bullet.rectangle.portrait"
                        )
                    }
                }
                if !otherLists.isEmpty {
                    Divider()
                }
                Button {
                    model.moveAfterCreatePaths = activePaths
                    model.showCreateChangeListSheet = true
                } label: {
                    Label(lang.t("新建更改列表并移动...", "New Changelist and Move..."), systemImage: "plus")
                }
            } label: {
                Label(lang.t("将文件移动到另一个更改列表", "Move Files to Another Changelist"), systemImage: "arrow.right.circle")
            }
        }

        Divider()

        Button {
            model.moveAfterCreatePaths = []
            model.showCreateChangeListSheet = true
        } label: {
            Label(lang.t("新建更改列表...", "New Changelist..."), systemImage: "plus")
        }

        if !list.isDefault {
            Button(role: .destructive) {
                model.deleteChangeList(id: list.id)
            } label: {
                Label(lang.t("删除更改列表", "Delete Changelist"), systemImage: "trash")
            }
        }

        if !list.isActive {
            Button {
                model.setActiveChangeList(id: list.id)
            } label: {
                Label(lang.t("设为活动更改列表", "Set Active Changelist"), systemImage: "bolt.circle")
            }
        }

        Button {
            model.editingChangeList = list
        } label: {
            Label(lang.t("编辑更改列表...", "Edit Changelist..."), systemImage: "pencil")
        }

        Button {
            model.toggleChangeListProtection(id: list.id)
        } label: {
            Label(
                list.isExcludedFromCommit
                    ? lang.t("关闭不提交保护", "Disable Commit Protection")
                    : lang.t("开启不提交保护", "Protect from Commit"),
                systemImage: list.isExcludedFromCommit ? "lock.open" : "lock"
            )
        }

        if list.isExcludedFromCommit && section.rememberedCleanCount > 0 {
            Button {
                model.pruneRememberedPaths(for: list.id)
            } label: {
                Label(
                    lang.t("清理 \(section.rememberedCleanCount) 个已还原路径", "Clear \(section.rememberedCleanCount) Clean Path(s)"),
                    systemImage: "sparkles"
                )
            }
        }

        Divider()

        Button {
            Task {
                await model.exportPatch(
                    for: section.allActiveFiles,
                    defaultName: list.displayName(in: lang)
                )
            }
        } label: {
            Label(lang.t("从本地更改创建补丁...", "Create Patch from Local Changes..."), systemImage: "doc.badge.plus")
        }
        .disabled(section.allActiveFiles.isEmpty)

        Button {
            Task {
                await model.copyPatchToClipboard(for: section.allActiveFiles)
            }
        } label: {
            Label(lang.t("作为补丁复制到剪贴板", "Copy as Patch to Clipboard"), systemImage: "doc.on.doc")
        }
        .disabled(section.allActiveFiles.isEmpty)

        Button {
            Task { await model.stashChangeList(section) }
        } label: {
            Label(lang.t("搁置 / 贮藏更改", "Shelve / Stash Changes"), systemImage: "archivebox")
        }
        .disabled(section.allActiveFiles.isEmpty)

        Divider()

        Button {
            Task { await model.refreshStatusAndChanges() }
        } label: {
            Label(lang.t("刷新", "Refresh"), systemImage: "arrow.clockwise")
        }
    }

    private func changeListFileRow(_ file: GitFileChange, in list: ChangeList, indent: CGFloat = 0) -> some View {
        let isSelected = model.selectedFile?.path == file.path
        let kind: GitChangeKind = {
            if file.isConflicted { return .unmerged }
            if file.isUntracked { return .untracked }
            return file.indexKind ?? file.workTreeKind ?? .modified
        }()
        let isChecked = !list.isExcludedFromCommit && model.selectedCommitPaths.contains(file.path)
        let listAccent = GitXTheme.accentColor(for: list.accentIndex)
        let otherLists = model.changeListState.lists.filter { $0.id != list.id }

        return ChangeListFileRowView(
            file: file,
            kind: kind,
            kindColor: GitXTheme.changeKindColor(kind, scheme: scheme),
            isChecked: isChecked,
            isProtected: list.isExcludedFromCommit,
            checkTint: listAccent,
            isSelected: isSelected,
            accentColor: GitXTheme.accentColor(for: model.repository.accentIndex),
            showDirectory: !file.directoryPath.isEmpty && !model.useTreeView,
            indent: indent,
            otherLists: otherLists,
            onToggleCheck: {
                model.toggleFileCommitSelection(file.path, in: list)
            },
            onCommitOnlyThisFile: {
                model.selectOnlyFilesForCommit([file.path], focusComposer: true)
            },
            onDiscard: {
                filePendingDiscard = file
            },
            onSelect: {
                model.selectFile(file, staged: false)
            },
            onCopyPath: {
                model.copyToClipboard(file.path, label: lang.t("已复制路径", "Copied path"))
            },
            onOpenSource: {
                model.openSourceFile(file)
            },
            onRevealInFinder: {
                model.revealSourceFileInFinder(file)
            },
            onCreatePatch: {
                Task { await model.exportPatch(for: [file], defaultName: file.fileName) }
            },
            onCopyPatch: {
                Task { await model.copyPatchToClipboard(for: [file]) }
            },
            onMoveToList: { targetId in
                model.moveFiles([file.path], to: targetId)
            },
            onMoveToNewList: {
                model.moveAfterCreatePaths = [file.path]
                model.showCreateChangeListSheet = true
            },
            onMoveToUnversioned: file.isUntracked ? {
                model.moveFilesToUnversioned([file.path])
            } : nil
        )
        .draggable(file.path)
    }

    private var unversionedFilesCard: some View {
        let accent = GitXTheme.changeKindColor(.untracked, scheme: scheme)
        let checkState = model.unversionedCheckState()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        model.isUnversionedCollapsed.toggle()
                    }
                } label: {
                    Image(systemName: model.isUnversionedCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    model.toggleUnversionedSelection()
                } label: {
                    Image(systemName: checkSymbol(for: checkState))
                        .font(.system(size: 13))
                        .foregroundStyle(checkState == .none ? .secondary : accent)
                }
                .buttonStyle(.plain)
                .disabled(model.allUnversionedFiles.isEmpty)
                .help(checkState == .all ? lang.t("取消勾选全部新增文件", "Uncheck all unversioned files") : lang.t("勾选全部新增文件", "Check all unversioned files"))

                Circle()
                    .fill(accent)
                    .frame(width: 7, height: 7)

                Text(lang.t("新增 / 未跟踪", "New / Unversioned"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)

                Text(lang.t("\(model.unversionedFiles.count) 个文件", "\(model.unversionedFiles.count) file(s)"))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 1.5)
                    .background(accent.opacity(0.13), in: Capsule())

                Spacer(minLength: 4)

                Menu {
                    unversionedMenuItems
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(GitXTheme.subtleFill(scheme: scheme), in: Circle())
                        .contentShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(lang.t("新增 / 未跟踪文件操作", "New / Unversioned Files Actions"))
            }
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
            .contextMenu {
                unversionedMenuItems
            }

            if !model.isUnversionedCollapsed {
                if model.unversionedFiles.isEmpty {
                    Text(model.allUnversionedFiles.isEmpty
                         ? lang.t("可将未跟踪文件拖回此处", "Drop untracked files here")
                         : lang.t("无匹配筛选条件的文件", "No files match filter"))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                } else if model.useTreeView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(model.unversionedTreeRows) { row in
                            if row.isDirectory {
                                treeDirectoryRow(
                                    row,
                                    accent: accent,
                                    isProtected: false,
                                    showCheckbox: true,
                                    otherLists: model.changeListState.lists.filter { !$0.isDefault },
                                    includeMoveToUnversioned: false
                                )
                            } else if let change = row.change {
                                unversionedFileRow(change, indent: CGFloat(row.depth * 14))
                            }
                        }
                    }
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(model.unversionedFiles) { file in
                            unversionedFileRow(file)
                        }
                    }
                }
            }
        }
        .glassCard(cornerRadius: 14, padding: 10)
        .overlay {
            if hoveredDropUnversioned {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(accent, lineWidth: 1.8)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(accent.opacity(scheme == .dark ? 0.12 : 0.08))
                    )
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: String.self) { droppedPaths, _ in
            let untrackedSet = Set(model.changes.filter(\.isUntracked).map(\.path))
            let validPaths = droppedPaths.filter { untrackedSet.contains($0) }
            guard !validPaths.isEmpty else { return false }
            model.moveFilesToUnversioned(validPaths)
            return true
        } isTargeted: { targeted in
            withAnimation(.easeOut(duration: 0.15)) {
                hoveredDropUnversioned = targeted
            }
        }
    }

    @ViewBuilder
    private var unversionedMenuItems: some View {
        let paths = model.allUnversionedFiles.map(\.path)
        let customLists = model.changeListState.lists.filter { !$0.isDefault }

        Button {
            model.selectOnlyFilesForCommit(paths, focusComposer: true)
        } label: {
            Label(lang.t("只提交这些新增文件...", "Commit Only Unversioned Files..."), systemImage: "checkmark.circle")
        }
        .disabled(paths.isEmpty)

        Button {
            Task { await model.stageUnversionedFiles() }
        } label: {
            Label(
                lang.t("全部加入版本控制 (git add)", "Add All to Version Control (git add)"),
                systemImage: "plus.circle"
            )
        }
        .disabled(paths.isEmpty)

        if !paths.isEmpty {
            Menu {
                ForEach(customLists) { target in
                    Button {
                        model.moveFiles(paths, to: target.id)
                    } label: {
                        Label(
                            target.displayName(in: lang),
                            systemImage: target.isExcludedFromCommit ? "lock.fill" : "list.bullet.rectangle.portrait"
                        )
                    }
                }
                if !customLists.isEmpty {
                    Divider()
                }
                Button {
                    model.moveAfterCreatePaths = paths
                    model.showCreateChangeListSheet = true
                } label: {
                    Label(lang.t("新建更改列表并移动...", "New Changelist and Move..."), systemImage: "plus")
                }
            } label: {
                Label(lang.t("将文件移动到更改列表", "Move Files to Changelist"), systemImage: "arrow.right.circle")
            }
        }

        Divider()

        Button {
            model.moveAfterCreatePaths = []
            model.showCreateChangeListSheet = true
        } label: {
            Label(lang.t("新建更改列表...", "New Changelist..."), systemImage: "plus")
        }

        Button {
            Task {
                await model.exportPatch(
                    for: model.allUnversionedFiles,
                    defaultName: "unversioned-files"
                )
            }
        } label: {
            Label(lang.t("从本地更改创建补丁...", "Create Patch from Local Changes..."), systemImage: "doc.badge.plus")
        }
        .disabled(paths.isEmpty)

        Button {
            Task { await model.copyPatchToClipboard(for: model.allUnversionedFiles) }
        } label: {
            Label(lang.t("作为补丁复制到剪贴板", "Copy as Patch to Clipboard"), systemImage: "doc.on.doc")
        }
        .disabled(paths.isEmpty)

        Button {
            Task { await model.stashUnversionedFiles() }
        } label: {
            Label(lang.t("搁置 / 贮藏这些新增文件", "Shelve / Stash Unversioned Files"), systemImage: "archivebox")
        }
        .disabled(paths.isEmpty)

        if !paths.isEmpty {
            Divider()
            Button(role: .destructive) {
                confirmDiscardUnversioned = true
            } label: {
                Label(lang.t("全部移至废纸篓...", "Move All to Trash..."), systemImage: "trash")
            }
        }

        Divider()

        Button {
            Task { await model.refreshStatusAndChanges() }
        } label: {
            Label(lang.t("刷新", "Refresh"), systemImage: "arrow.clockwise")
        }
    }

    private func unversionedFileRow(_ file: GitFileChange, indent: CGFloat = 0) -> some View {
        let isSelected = model.selectedFile?.path == file.path
        let isChecked = model.selectedCommitPaths.contains(file.path)
        let accent = GitXTheme.changeKindColor(.untracked, scheme: scheme)

        return ChangeListFileRowView(
            file: file,
            kind: .untracked,
            kindColor: accent,
            isChecked: isChecked,
            isProtected: false,
            checkTint: accent,
            isSelected: isSelected,
            accentColor: GitXTheme.accentColor(for: model.repository.accentIndex),
            showDirectory: !file.directoryPath.isEmpty && !model.useTreeView,
            indent: indent,
            otherLists: model.changeListState.lists.filter { !$0.isDefault },
            onToggleCheck: {
                model.toggleUnversionedFileSelection(file.path)
            },
            onCommitOnlyThisFile: {
                model.selectOnlyFilesForCommit([file.path], focusComposer: true)
            },
            onDiscard: {
                filePendingDiscard = file
            },
            onSelect: {
                model.selectFile(file, staged: false)
            },
            onCopyPath: {
                model.copyToClipboard(file.path, label: lang.t("已复制路径", "Copied path"))
            },
            onOpenSource: {
                model.openSourceFile(file)
            },
            onRevealInFinder: {
                model.revealSourceFileInFinder(file)
            },
            onCreatePatch: {
                Task { await model.exportPatch(for: [file], defaultName: file.fileName) }
            },
            onCopyPatch: {
                Task { await model.copyPatchToClipboard(for: [file]) }
            },
            onMoveToList: { targetId in
                model.moveFiles([file.path], to: targetId)
            },
            onMoveToNewList: {
                model.moveAfterCreatePaths = [file.path]
                model.showCreateChangeListSheet = true
            },
            onMoveToUnversioned: nil,
            onStageIntoChanges: {
                Task { await model.stageFile(file) }
            }
        )
        .draggable(file.path)
    }

    private func treeDirectoryRow(
        _ row: FlatFileTreeRow,
        accent: Color,
        isProtected: Bool,
        showCheckbox: Bool,
        otherLists: [ChangeList],
        includeMoveToUnversioned: Bool
    ) -> some View {
        let dirCheckState = model.checkState(forFilePaths: row.descendantFilePaths, isProtected: isProtected)
        return HStack(spacing: 6) {
            Button {
                withAnimation(.easeOut(duration: 0.14)) {
                    model.toggleTreeDirectoryCollapsed(row.collapseKey)
                }
            } label: {
                Image(systemName: row.isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 12, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCheckbox {
                if isProtected {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(hex: 0xF29F3D).opacity(0.85))
                        .frame(width: 14, height: 14)
                } else {
                    Button {
                        model.toggleFilesCommitSelection(row.descendantFilePaths, isProtected: isProtected)
                    } label: {
                        Image(systemName: checkSymbol(for: dirCheckState))
                            .font(.system(size: 13))
                            .foregroundStyle(dirCheckState == .none ? .secondary : accent)
                    }
                    .buttonStyle(.plain)
                    .help(dirCheckState == .all ? lang.t("取消勾选此目录", "Uncheck directory") : lang.t("勾选此目录下全部文件", "Check all files in directory"))
                }
            }

            Image(systemName: "folder.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(accent.opacity(0.85))

            Text(row.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isProtected ? .secondary : .primary)
                .lineLimit(1)

            Text("\(row.descendantFilePaths.count)")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.tertiary)

            Spacer(minLength: 4)
        }
        .padding(.leading, CGFloat(row.depth * 14 + 4))
        .padding(.trailing, 6)
        .padding(.vertical, 3.5)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.14)) {
                model.toggleTreeDirectoryCollapsed(row.collapseKey)
            }
        }
        .contextMenu {
            if showCheckbox && !isProtected {
                Button(dirCheckState == .all ? lang.t("取消勾选此目录", "Uncheck Directory") : lang.t("勾选此目录下全部文件", "Check Directory")) {
                    model.toggleFilesCommitSelection(row.descendantFilePaths, isProtected: isProtected)
                }
            }
            if isChangeListMode {
                Menu(lang.t("将此目录 \(row.descendantFilePaths.count) 个文件移动到", "Move \(row.descendantFilePaths.count) File(s) to")) {
                    ForEach(otherLists) { target in
                        Button {
                            model.moveFiles(row.descendantFilePaths, to: target.id)
                        } label: {
                            Label(
                                target.displayName(in: lang),
                                systemImage: target.isExcludedFromCommit ? "lock.fill" : "list.bullet.rectangle.portrait"
                            )
                        }
                    }
                    if includeMoveToUnversioned {
                        Divider()
                        Button {
                            model.moveFilesToUnversioned(row.descendantFilePaths)
                        } label: {
                            Label(lang.t("移回新增 / 未跟踪", "Move Back to New / Unversioned"), systemImage: "arrow.uturn.down.circle")
                        }
                    }
                    if !otherLists.isEmpty {
                        Divider()
                    }
                    Button {
                        model.moveAfterCreatePaths = row.descendantFilePaths
                        model.showCreateChangeListSheet = true
                    } label: {
                        Label(lang.t("新建变更列表并移动...", "New Changelist and Move..."), systemImage: "plus")
                    }
                }
            }
        }
    }

    private func checkSymbol(for state: ChangeListCheckState) -> String {
        switch state {
        case .all: return "checkmark.square.fill"
        case .partial: return "minus.square.fill"
        case .none: return "square"
        }
    }

    // MARK: - Staging Mode Card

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
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(accent.opacity(0.12), in: Capsule())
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
                            treeDirectoryRow(
                                row,
                                accent: accent,
                                isProtected: false,
                                showCheckbox: false,
                                otherLists: [],
                                includeMoveToUnversioned: false
                            )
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

        return ChangeFileRowView(
            file: file,
            kind: kind,
            kindColor: badgeColor(for: kind),
            staged: staged,
            isSelected: isSelected,
            accentColor: GitXTheme.accentColor(for: model.repository.accentIndex),
            showDirectory: !file.directoryPath.isEmpty && !model.useTreeView,
            indent: indent,
            onToggleStage: {
                Task {
                    if staged {
                        await model.unstageFile(file)
                    } else {
                        await model.stageFile(file)
                    }
                }
            },
            onDiscard: {
                filePendingDiscard = file
            },
            onSelect: {
                model.selectFile(file, staged: staged)
            },
            onCopyPath: {
                model.copyToClipboard(file.path, label: lang.t("已复制路径", "Copied path"))
            }
        )
    }

    private func badgeColor(for kind: GitChangeKind) -> Color {
        GitXTheme.changeKindColor(kind, scheme: scheme)
    }
}

private struct CommitComposerView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @FocusState private var isSummaryFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lang.t("提交说明", "Commit Message"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                if model.changesViewMode == .changelists {
                    let count = model.selectedFilesForChangeListCommit.count
                    let targetList = model.selectedCommitChangeList
                    let accent = targetList.map { GitXTheme.accentColor(for: $0.accentIndex) }
                        ?? GitXTheme.accentColor(for: model.repository.accentIndex)
                    let badgeText: String = {
                        if let targetList {
                            return lang.t("\(targetList.displayName(in: lang)) · \(count) 个文件", "\(targetList.displayName(in: lang)) · \(count)")
                        }
                        return lang.t("已选 \(count) 个文件", "\(count) selected")
                    }()
                    Text(badgeText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(count > 0 ? accent : .secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            (count > 0 ? accent : Color.secondary).opacity(scheme == .dark ? 0.18 : 0.11),
                            in: Capsule()
                        )
                }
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
                .help(
                    store.settings.aiConfig.isEnabled
                        ? (model.changesViewMode == .changelists
                            ? lang.t("根据已勾选文件的 Diff 生成提交信息", "Generate commit message from checked files' diff")
                            : lang.t("根据已暂存 Diff 生成提交信息", "Generate commit message from staged diff"))
                        : lang.t("请先在设置中启用 AI 助手", "Enable AI Assistant in Settings first")
                )
            }

            TextField(lang.t("摘要（如 feat(ui): 优化仓库卡片状态）", "Summary (e.g. feat(ui): refine repo card status)"), text: $model.commitSummary)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .focused($isSummaryFocused)
                .padding(.horizontal, 11)
                .padding(.vertical, 8.5)
                .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                }
                .onSubmit {
                    if model.canCommit {
                        Task { await model.submitCommit() }
                    }
                }
                .onChange(of: model.commitComposerFocusToken) { _, _ in
                    isSummaryFocused = true
                }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $model.commitBody)
                    .font(.system(size: 12))
                    .scrollContentBackground(.hidden)
                    .frame(height: 76)
                    .padding(6)

                if model.commitBody.isEmpty {
                    Text(lang.t("详细描述（可选）", "Extended description (optional)"))
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }
            .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
            }

            HStack(spacing: 12) {
                Toggle("Amend", isOn: Binding(
                    get: { model.isAmend },
                    set: { val in Task { await model.toggleAmend(val) } }
                ))
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

                Toggle(lang.t("提交后推送", "Push after commit"), isOn: $model.pushAfterCommit)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))

                Spacer()

                Button {
                    Task { await model.submitCommit() }
                } label: {
                    Text(model.isAmend ? lang.t("修补提交", "Amend") : (model.pushAfterCommit ? lang.t("提交并推送", "Commit & Push") : lang.t("提交", "Commit")))
                }
                .buttonStyle(GlassPrimaryButtonStyle(accentIndex: model.repository.accentIndex, size: .regular))
                .disabled(!model.canCommit)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .glassCard(cornerRadius: 14, padding: 13)
    }
}

private struct ChangeFileRowView: View {
    let file: GitFileChange
    let kind: GitChangeKind
    let kindColor: Color
    let staged: Bool
    let isSelected: Bool
    let accentColor: Color
    let showDirectory: Bool
    let indent: CGFloat
    let onToggleStage: () -> Void
    let onDiscard: () -> Void
    let onSelect: () -> Void
    let onCopyPath: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleStage) {
                Image(systemName: staged ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13.5))
                    .foregroundStyle(staged ? Color(hex: 0x10B981) : .secondary)
            }
            .buttonStyle(.plain)
            .help(staged ? lang.t("取消暂存", "Unstage") : lang.t("暂存文件", "Stage File"))

            Text(kind.label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(kindColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

            HStack(spacing: 6) {
                Text(file.fileName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(GitXTheme.changeFileNameColor(kind, scheme: scheme))
                    .strikethrough(kind == .deleted)
                    .lineLimit(1)
                    .layoutPriority(1)
                if showDirectory {
                    Text(file.directoryPath)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 4)

            if !staged {
                Button(action: onDiscard) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isHovered ? .primary : .secondary)
                        .frame(width: 24, height: 24)
                        .background(isHovered ? GitXTheme.subtleFill(scheme: scheme) : Color.clear, in: Circle())
                }
                .buttonStyle(.plain)
                .help(file.isUntracked ? lang.t("移到废纸篓", "Move to Trash") : lang.t("丢弃改动", "Discard Changes"))
            }
        }
        .padding(.leading, indent + 6)
        .padding(.trailing, 6)
        .padding(.vertical, 6.5)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accentColor.opacity(0.15))
            } else if isHovered {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(GitXTheme.subtleFill(scheme: scheme))
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onSelect)
        .contextMenu {
            Button(staged ? lang.t("取消暂存", "Unstage") : lang.t("暂存文件", "Stage File"), action: onToggleStage)
            if !staged {
                Button(file.isUntracked ? lang.t("移到废纸篓", "Move to Trash") : lang.t("丢弃改动", "Discard Changes"), role: .destructive, action: onDiscard)
            }
            Divider()
            Button(lang.t("复制相对路径", "Copy Relative Path"), action: onCopyPath)
        }
    }
}

private struct ChangeListFileRowView: View {
    let file: GitFileChange
    let kind: GitChangeKind
    let kindColor: Color
    let isChecked: Bool
    let isProtected: Bool
    let checkTint: Color
    let isSelected: Bool
    let accentColor: Color
    let showDirectory: Bool
    let indent: CGFloat
    let otherLists: [ChangeList]
    let onToggleCheck: () -> Void
    let onCommitOnlyThisFile: () -> Void
    let onDiscard: () -> Void
    let onSelect: () -> Void
    let onCopyPath: () -> Void
    let onOpenSource: () -> Void
    let onRevealInFinder: () -> Void
    let onCreatePatch: () -> Void
    let onCopyPatch: () -> Void
    let onMoveToList: (UUID) -> Void
    let onMoveToNewList: () -> Void
    var onMoveToUnversioned: (() -> Void)? = nil
    var onStageIntoChanges: (() -> Void)? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 7) {
            if isProtected {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: 0xF29F3D).opacity(0.85))
                    .frame(width: 14, height: 14)
                    .help(lang.t("受保护文件，不会随提交带入", "Protected file; excluded from commits"))
            } else {
                Button(action: onToggleCheck) {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 13.5))
                        .foregroundStyle(isChecked ? checkTint : .secondary)
                }
                .buttonStyle(.plain)
                .help(isChecked ? lang.t("取消勾选提交", "Exclude from commit") : lang.t("勾选加入提交", "Include in commit"))
            }

            Text(kind.label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 17, height: 17)
                .background(kindColor, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))

            HStack(spacing: 6) {
                Text(file.fileName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(GitXTheme.changeFileNameColor(kind, scheme: scheme, isProtected: isProtected))
                    .strikethrough(kind == .deleted)
                    .lineLimit(1)
                    .layoutPriority(1)
                if showDirectory {
                    Text(file.directoryPath)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 4)

            Button(action: onDiscard) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isHovered ? .primary : .secondary)
                    .frame(width: 24, height: 24)
                    .background(isHovered ? GitXTheme.subtleFill(scheme: scheme) : Color.clear, in: Circle())
            }
            .buttonStyle(.plain)
            .help(file.isUntracked ? lang.t("移到废纸篓", "Move to Trash") : lang.t("丢弃改动", "Discard Changes"))
        }
        .padding(.leading, indent + 6)
        .padding(.trailing, 6)
        .padding(.vertical, 6.5)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accentColor.opacity(0.15))
            } else if isHovered {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(GitXTheme.subtleFill(scheme: scheme))
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onSelect)
        .contextMenu {
            if !isProtected {
                Button(action: onCommitOnlyThisFile) {
                    Label(lang.t("只提交此文件...", "Commit This File Only..."), systemImage: "checkmark.circle")
                }
                Button(isChecked ? lang.t("取消勾选提交", "Exclude from Commit") : lang.t("勾选加入提交", "Include in Commit"), action: onToggleCheck)
            }

            Button(role: .destructive, action: onDiscard) {
                Label(
                    file.isUntracked ? lang.t("移到废纸篓...", "Move to Trash...") : lang.t("回滚改动...", "Rollback Changes..."),
                    systemImage: file.isUntracked ? "trash" : "arrow.uturn.backward"
                )
            }

            Divider()

            Menu {
                ForEach(otherLists) { target in
                    Button {
                        onMoveToList(target.id)
                    } label: {
                        Label(
                            target.displayName(in: lang),
                            systemImage: target.isExcludedFromCommit ? "lock.fill" : "list.bullet.rectangle.portrait"
                        )
                    }
                }
                if let onMoveToUnversioned {
                    Divider()
                    Button(action: onMoveToUnversioned) {
                        Label(lang.t("移回新增 / 未跟踪", "Move Back to New / Unversioned"), systemImage: "arrow.uturn.down.circle")
                    }
                }
                if !otherLists.isEmpty {
                    Divider()
                }
                Button(action: onMoveToNewList) {
                    Label(lang.t("新建更改列表并移动...", "New Changelist and Move..."), systemImage: "plus")
                }
            } label: {
                Label(lang.t("移动到另一个更改列表", "Move to Another Changelist"), systemImage: "arrow.right.circle")
            }

            Button(action: onMoveToNewList) {
                Label(lang.t("新建更改列表...", "New Changelist..."), systemImage: "plus")
            }

            if let onStageIntoChanges {
                Button(action: onStageIntoChanges) {
                    Label(lang.t("添加到版本控制 (git add)", "Add to Version Control (git add)"), systemImage: "plus.circle")
                }
            }

            Divider()

            Button(action: onOpenSource) {
                Label(lang.t("打开源文件", "Open Source File"), systemImage: "arrow.up.forward.app")
            }

            Button(action: onRevealInFinder) {
                Label(lang.t("在 Finder 中显示", "Reveal in Finder"), systemImage: "folder")
            }

            Divider()

            Button(action: onCreatePatch) {
                Label(lang.t("从本地更改创建补丁...", "Create Patch from Local Changes..."), systemImage: "doc.badge.plus")
            }

            Button(action: onCopyPatch) {
                Label(lang.t("作为补丁复制到剪贴板", "Copy as Patch to Clipboard"), systemImage: "doc.on.doc")
            }

            Button(action: onCopyPath) {
                Label(lang.t("复制相对路径", "Copy Relative Path"), systemImage: "link")
            }
        }
    }
}
