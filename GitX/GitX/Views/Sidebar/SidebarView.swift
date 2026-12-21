import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var sidebarSearch = ""

    // Drag & Drop state (hover state is isolated per row view to avoid full sidebar re-renders)
    @State private var draggingRepoId: UUID?
    @State private var dropVersionByRepo: [UUID: Int] = [:]
    @State private var dropTargetGroupId: UUID?
    @State private var dropTargetUngrouped = false
    @State private var dropTargetPinned = false
    @State private var dropTargetRepoId: UUID?

    var body: some View {
        VStack(spacing: 0) {
            // Brand header (keeps space clear for macOS traffic lights)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(hex: 0xF06A4E))
                        .frame(width: 8, height: 8)
                    Text("GitX")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background {
                    Capsule(style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.85))
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                        }
                }

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        store.showQuickSwitcher = true
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("⌘K")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(GitXTheme.subtleFill(scheme: scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("快速切换仓库 (⌘K)")
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 10)

            // Search box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                TextField("过滤仓库...", text: $sidebarSearch)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !sidebarSearch.isEmpty {
                    Button {
                        sidebarSearch = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(GitXTheme.subtleFill(scheme: scheme))
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    // Pinned global destinations
                    sidebarPrimaryRow(
                        title: "全局总览",
                        icon: "square.grid.2x2.fill",
                        tint: Color(hex: 0x4A8EF7),
                        badge: store.dirtyCount > 0 ? "\(store.dirtyCount)" : nil,
                        isSelected: store.selectedDestination == .dashboard
                    ) {
                        store.selectedDestination = .dashboard
                    }

                    sidebarPrimaryRow(
                        title: "数据统计",
                        icon: "chart.bar.xaxis",
                        tint: Color(hex: 0x39B87A),
                        badge: store.globalStats?.todayCommits ?? 0 > 0 ? "+\(store.globalStats!.todayCommits)" : nil,
                        isSelected: store.selectedDestination == .globalStats
                    ) {
                        store.selectedDestination = .globalStats
                    }

                    Divider()
                        .padding(.vertical, 8)
                        .padding(.horizontal, 6)

                    // Pinned repositories
                    let pinned = filteredRepos(store.repositories.filter(\.isPinned))
                    if !pinned.isEmpty {
                        sectionHeader("已置顶", count: pinned.count, isDropTargeted: dropTargetPinned)
                            .onDrop(
                                of: [.plainText],
                                delegate: makeDropDelegate(
                                    toGroup: nil,
                                    pin: true,
                                    onTargetChange: { targeted in dropTargetPinned = targeted }
                                )
                            )

                        ForEach(pinned) { repo in
                            repoRow(repo)
                        }
                        Spacer().frame(height: 6)
                    }

                    // Grouped repositories (placed above ungrouped so folders are immediately visible)
                    ForEach(store.groups) { group in
                        let groupRepos = filteredRepos(store.repositories.filter { $0.groupId == group.id && !$0.isPinned })
                        let isGroupTargeted = dropTargetGroupId == group.id

                        if !groupRepos.isEmpty || sidebarSearch.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: group.isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(isGroupTargeted ? Color(hex: 0x3B82F6) : Color.secondary.opacity(0.6))
                                    .frame(width: 11)
                                Image(systemName: group.isExpanded ? "folder.fill" : "folder")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(isGroupTargeted ? Color(hex: 0x3B82F6) : Color.secondary)
                                Text(group.name)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(isGroupTargeted ? Color(hex: 0x2563EB) : .secondary)
                                Spacer()
                                Text("\(groupRepos.count)")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(isGroupTargeted ? Color(hex: 0x2563EB) : Color.secondary.opacity(0.7))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(
                                        isGroupTargeted ? Color(hex: 0x3B82F6).opacity(0.16) : Color.clear,
                                        in: Capsule()
                                    )
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isGroupTargeted ? Color(hex: 0x3B82F6).opacity(0.12) : Color.clear)
                                    .overlay {
                                        if isGroupTargeted {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color(hex: 0x3B82F6).opacity(0.65), lineWidth: 1.5)
                                        }
                                    }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onTapGesture {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                    store.toggleGroupExpanded(group.id)
                                }
                            }
                            .onDrop(
                                of: [.plainText],
                                delegate: makeDropDelegate(
                                    toGroup: group.id,
                                    pin: false,
                                    onTargetChange: { targeted in
                                        withAnimation(.easeInOut(duration: 0.14)) {
                                            dropTargetGroupId = targeted ? group.id : (dropTargetGroupId == group.id ? nil : dropTargetGroupId)
                                        }
                                    }
                                )
                            )
                            .contextMenu {
                                Button("删除分组（保留仓库）", role: .destructive) {
                                    store.deleteGroup(group.id)
                                }
                            }

                            if group.isExpanded || !sidebarSearch.isEmpty {
                                if groupRepos.isEmpty && sidebarSearch.isEmpty {
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.down.doc")
                                            .font(.system(size: 10.5))
                                        Text("拖拽仓库到此分组")
                                            .font(.system(size: 10.5, weight: .medium))
                                    }
                                    .foregroundStyle(isGroupTargeted ? Color(hex: 0x2563EB) : Color.secondary.opacity(0.75))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 8)
                                    .background {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(isGroupTargeted ? Color(hex: 0x3B82F6).opacity(0.10) : GitXTheme.subtleFill(scheme: scheme).opacity(0.45))
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .strokeBorder(
                                                        isGroupTargeted ? Color(hex: 0x3B82F6).opacity(0.7) : Color.secondary.opacity(0.22),
                                                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                                                    )
                                            }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .padding(.leading, 18)
                                    .padding(.trailing, 4)
                                    .padding(.vertical, 2)
                                    .onDrop(
                                        of: [.plainText],
                                        delegate: makeDropDelegate(
                                            toGroup: group.id,
                                            pin: false,
                                            onTargetChange: { targeted in
                                                withAnimation(.easeInOut(duration: 0.14)) {
                                                    dropTargetGroupId = targeted ? group.id : (dropTargetGroupId == group.id ? nil : dropTargetGroupId)
                                                }
                                            }
                                        )
                                    )
                                } else {
                                    ForEach(groupRepos) { repo in
                                        repoRow(repo, indent: 12)
                                    }
                                }
                            }

                            Spacer().frame(height: 4)
                        }
                    }

                    // Ungrouped repositories (always show header when groups exist so users can drag out)
                    let ungrouped = filteredRepos(store.repositories.filter { $0.groupId == nil && !$0.isPinned })
                    if !ungrouped.isEmpty || !store.groups.isEmpty {
                        sectionHeader(
                            store.groups.isEmpty ? "本地仓库" : "未分组",
                            count: ungrouped.count,
                            isDropTargeted: dropTargetUngrouped
                        )
                        .onDrop(
                            of: [.plainText],
                            delegate: makeDropDelegate(
                                toGroup: nil,
                                pin: false,
                                onTargetChange: { targeted in dropTargetUngrouped = targeted }
                            )
                        )

                        ForEach(ungrouped) { repo in
                            repoRow(repo)
                        }
                    }

                    if store.repositories.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "tray")
                                .font(.system(size: 22))
                                .foregroundStyle(.tertiary)
                            Text("还没有仓库")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            if SourcetreeImporter.canImport() {
                                Button("一键导入 Sourcetree") {
                                    store.showSourcetreeImportSheet = true
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 16)
            }

            Divider()

            // Bottom action bar
            HStack(spacing: 6) {
                Menu {
                    Button {
                        store.addLocalRepositoryPanel()
                    } label: {
                        Label("添加已有本地仓库...", systemImage: "folder.badge.plus")
                    }
                    Button {
                        store.showCloneSheet = true
                    } label: {
                        Label("从 URL 克隆...", systemImage: "arrow.down.circle")
                    }
                    Button {
                        store.initNewRepositoryPanel()
                    } label: {
                        Label("初始化全新仓库...", systemImage: "plus.square")
                    }
                    Divider()
                    Button {
                        store.showScanSheet = true
                    } label: {
                        Label("扫描文件夹批量导入...", systemImage: "doc.text.magnifyingglass")
                    }
                    if SourcetreeImporter.canImport() {
                        Button {
                            store.showSourcetreeImportSheet = true
                        } label: {
                            Label("从 Sourcetree 导入...", systemImage: "square.and.arrow.down.on.square")
                        }
                    }
                    Divider()
                    Button {
                        store.showNewGroupSheet = true
                    } label: {
                        Label("新建分组...", systemImage: "folder.badge.gearshape")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 13))
                        Text("添加仓库")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                }
                .menuStyle(.borderlessButton)

                Spacer()

                Button {
                    Task { await store.refreshAllStatuses() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(store.isRefreshingStatuses ? 360 : 0))
                        .animation(store.isRefreshingStatuses ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: store.isRefreshingStatuses)
                }
                .buttonStyle(.plain)
                .help("刷新所有仓库状态 (⌘R)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
        }
    }

    private func makeDropDelegate(
        toGroup groupId: UUID?,
        before targetRepoId: UUID? = nil,
        pin: Bool,
        onTargetChange: @escaping (Bool) -> Void
    ) -> SidebarRepoDropDelegate {
        SidebarRepoDropDelegate(
            draggingRepoId: $draggingRepoId,
            onTargetChange: onTargetChange,
            onPerformMove: { repoId in
                // Defer mutation to next main-queue turn so AppKit tears down the drag session
                // cleanly before SwiftUI moves the row into its destination group.
                dropTargetGroupId = nil
                dropTargetUngrouped = false
                dropTargetPinned = false
                dropTargetRepoId = nil
                draggingRepoId = nil

                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        store.moveRepository(repoId, toGroup: groupId, before: targetRepoId, pin: pin)
                        dropVersionByRepo[repoId, default: 0] += 1
                    }
                }
            }
        )
    }

    private func filteredRepos(_ list: [SavedRepository]) -> [SavedRepository] {
        let q = sidebarSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return list }
        return list.filter { $0.name.lowercased().contains(q) || $0.path.lowercased().contains(q) }
    }

    private func sectionHeader(_ title: String, count: Int, isDropTargeted: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isDropTargeted ? Color(hex: 0x2563EB) : .secondary)
            Spacer()
            Text("\(count)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(isDropTargeted ? Color(hex: 0x2563EB) : Color.secondary.opacity(0.65))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isDropTargeted ? Color(hex: 0x3B82F6).opacity(0.12) : Color.clear)
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color(hex: 0x3B82F6).opacity(0.6), lineWidth: 1.2)
                    }
                }
        }
        .contentShape(Rectangle())
    }

    private func sidebarPrimaryRow(
        title: String,
        icon: String,
        tint: Color,
        badge: String?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? tint : tint.opacity(0.15))
                        .frame(width: 24, height: 24)
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : tint)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(.primary)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(tint.opacity(0.14), in: Capsule())
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.9))
                        .shadow(color: Color.black.opacity(scheme == .dark ? 0.2 : 0.05), radius: 5, x: 0, y: 2)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func repoRow(_ repo: SavedRepository, indent: CGFloat = 0) -> some View {
        let isSelected = store.selectedDestination == .repository(repo.id)
        let summary = store.statusSummaries[repo.id]
        let isInsertTarget = dropTargetRepoId == repo.id

        return SidebarHoverableRow(isSelected: isSelected) {
            HStack(spacing: 8) {
                RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 22, cornerRadius: 6)

                VStack(alignment: .leading, spacing: 1) {
                    Text(repo.name)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(summary?.isMissing == true ? .secondary : .primary)
                        .lineLimit(1)
                    if let summary, !summary.isMissing {
                        Text(summary.currentBranch)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    } else if summary?.isMissing == true {
                        Text("路径失效")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xF59E0B))
                    }
                }

                Spacer(minLength: 4)

                if let summary {
                    if summary.isMissing {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: 0xF59E0B))
                    } else {
                        HStack(spacing: 3) {
                            if summary.aheadCount > 0 {
                                Text("↑\(summary.aheadCount)")
                                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(hex: 0x3B82F6))
                            }
                            if summary.totalDirtyCount > 0 {
                                Text("\(summary.totalDirtyCount)")
                                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color(hex: 0xF06A4E), in: Capsule())
                            }
                        }
                    }
                }
            }
            .padding(.leading, 8 + indent)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
        }
        .overlay(alignment: .top) {
            if isInsertTarget {
                Capsule()
                    .fill(Color(hex: 0x3B82F6))
                    .frame(height: 2)
                    .padding(.leading, 8 + indent)
                    .padding(.trailing, 8)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture {
            store.selectedDestination = .repository(repo.id)
        }
        .onDrag {
            draggingRepoId = repo.id
            return NSItemProvider(object: repo.id.uuidString as NSString)
        } preview: {
            HStack(spacing: 7) {
                RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 20, cornerRadius: 5)
                Text(repo.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
            }
        }
        .onDrop(
            of: [.plainText],
            delegate: makeDropDelegate(
                toGroup: repo.groupId,
                before: repo.id,
                pin: repo.isPinned,
                onTargetChange: { targeted in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        dropTargetRepoId = targeted ? repo.id : (dropTargetRepoId == repo.id ? nil : dropTargetRepoId)
                    }
                }
            )
        )
        .contextMenu {
            Button(repo.isPinned ? "取消置顶" : "置顶仓库") {
                store.togglePin(repo.id)
            }
            Button("在 Finder 中显示") {
                store.openInFinder(repo)
            }
            Button("在终端中打开") {
                store.openInTerminal(repo)
            }
            if !store.groups.isEmpty {
                Menu("移动到分组") {
                    Button("未分组") { store.moveRepository(repo.id, toGroup: nil) }
                    Divider()
                    ForEach(store.groups) { group in
                        Button(group.name) { store.moveRepository(repo.id, toGroup: group.id) }
                    }
                }
            }
            Divider()
            Button("抓取远端 (Fetch)") {
                Task { await store.fetchSingleRepository(repo) }
            }
            Button("从列表移除", role: .destructive) {
                store.removeRepository(repo.id)
            }
        }
        .id("\(repo.id.uuidString)-\(dropVersionByRepo[repo.id] ?? 0)")
    }
}

private struct SidebarHoverableRow<Content: View>: View {
    let isSelected: Bool
    @ViewBuilder let content: Content
    @State private var isHovered = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.9))
                        .shadow(color: Color.black.opacity(scheme == .dark ? 0.2 : 0.05), radius: 5, x: 0, y: 2)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(GitXTheme.subtleFill(scheme: scheme))
                }
            }
            .onHover { isHovered = $0 }
    }
}

private struct SidebarRepoDropDelegate: DropDelegate {
    @Binding var draggingRepoId: UUID?
    let onTargetChange: (Bool) -> Void
    let onPerformMove: (UUID) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        draggingRepoId != nil || info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) {
        onTargetChange(true)
    }

    func dropExited(info: DropInfo) {
        onTargetChange(false)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        onTargetChange(false)

        if let id = draggingRepoId {
            onPerformMove(id)
            return true
        }

        guard let provider = info.itemProviders(for: [.plainText]).first else {
            return false
        }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let string = object as? String, let uuid = UUID(uuidString: string) else { return }
            DispatchQueue.main.async {
                onPerformMove(uuid)
            }
        }
        return true
    }
}
