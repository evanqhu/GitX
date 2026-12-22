import SwiftUI

struct RepoRefDrawerView: View {
    @Bindable var model: RepositoryWorkspaceModel
    var width: CGFloat = WorkspaceLayoutMetrics.refDrawerRegularWidth
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang

    @State private var localExpanded = true
    @State private var remoteExpanded = false
    @State private var stashesExpanded = true
    @State private var tagsExpanded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Local Branches
                drawerSection(
                    title: lang.t("本地分支", "Local Branches"),
                    icon: "arrow.triangle.branch",
                    count: model.localBranches.count,
                    tint: Color(hex: 0x10B981),
                    isExpanded: $localExpanded,
                    addHelp: lang.t("新建分支", "New Branch")
                ) {
                    model.branchStartPoint = nil
                    model.showCreateBranchSheet = true
                } content: {
                    ForEach(model.localBranches) { branch in
                        branchRow(branch)
                    }
                }

                // Stashes
                drawerSection(
                    title: lang.t("已贮藏", "Stashes"),
                    icon: "archivebox",
                    count: model.stashes.count,
                    tint: Color(hex: 0x8B5CF6),
                    isExpanded: $stashesExpanded,
                    addHelp: lang.t("保存贮藏", "Save Stash")
                ) {
                    model.showSaveStashSheet = true
                } content: {
                    if model.stashes.isEmpty {
                        Text(lang.t("暂无贮藏", "No stashes"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(model.stashes) { stash in
                            stashRow(stash)
                        }
                    }
                }

                // Remote Branches
                if !model.remoteBranches.isEmpty {
                    drawerSection(
                        title: lang.t("远程分支", "Remote Branches"),
                        icon: "cloud",
                        count: model.remoteBranches.count,
                        tint: Color(hex: 0x3B82F6),
                        isExpanded: $remoteExpanded
                    ) {
                        ForEach(model.remoteBranches) { branch in
                            branchRow(branch)
                        }
                    }
                }

                // Tags
                drawerSection(
                    title: lang.t("标签", "Tags"),
                    icon: "tag",
                    count: model.tags.count,
                    tint: Color(hex: 0xF59E0B),
                    isExpanded: $tagsExpanded,
                    addHelp: lang.t("新建标签", "New Tag")
                ) {
                    model.tagTargetHash = nil
                    model.showCreateTagSheet = true
                } content: {
                    if model.tags.isEmpty {
                        Text(lang.t("暂无标签", "No tags"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(model.tags.prefix(30)) { tag in
                            tagRow(tag)
                        }
                    }
                }
            }
            .padding(10)
        }
        .frame(width: width)
        .glassCard(cornerRadius: 16, padding: 0)
    }

    private func drawerSection<Content: View>(
        title: String,
        icon: String,
        count: Int,
        tint: Color,
        isExpanded: Binding<Bool>,
        addHelp: String? = nil,
        onAdd: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        isExpanded.wrappedValue.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 10)
                        Image(systemName: icon)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(tint)
                        Text(title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("\(count)")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let onAdd {
                    GlassCircleIconButton(
                        symbol: "plus",
                        size: 22,
                        iconSize: 10,
                        help: addHelp ?? lang.t("新建", "New"),
                        action: onAdd
                    )
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)

            if isExpanded.wrappedValue {
                VStack(alignment: .leading, spacing: 1) {
                    content()
                }
            }
        }
    }

    private func branchRow(_ branch: GitBranch) -> some View {
        DrawerHoverRow(isActive: branch.isCurrent) {
            HStack(spacing: 6.5) {
                Image(systemName: branch.isCurrent ? "checkmark.circle.fill" : (branch.isRemote ? "cloud" : "arrow.triangle.branch"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(branch.isCurrent ? Color(hex: 0x10B981) : (branch.isRemote ? Color(hex: 0x3B82F6) : Color.secondary))
                    .frame(width: 13)
                Text(branch.name)
                    .font(.system(size: 12, weight: branch.isCurrent ? .bold : .regular))
                    .foregroundStyle(branch.isCurrent ? Color.primary : Color.primary.opacity(0.84))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 2)
                if branch.ahead > 0 {
                    Text("↑\(branch.ahead)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x3B82F6))
                }
                if branch.behind > 0 {
                    Text("↓\(branch.behind)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x8B5CF6))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onTapGesture(count: 2) {
            if !branch.isCurrent {
                Task { await model.checkoutBranch(branch.name) }
            }
        }
        .contextMenu {
            if !branch.isCurrent {
                Button(lang.t("切换到此分支", "Checkout Branch")) {
                    Task { await model.checkoutBranch(branch.name) }
                }
                Button(lang.t("合并到当前分支", "Merge into Current Branch")) {
                    Task { await model.mergeBranch(branch.name) }
                }
                if !branch.isRemote {
                    Divider()
                    Button(lang.t("删除分支", "Delete Branch"), role: .destructive) {
                        Task { await model.deleteBranch(branch.name) }
                    }
                }
            } else {
                Button(lang.t("基于当前新建分支...", "New Branch from Here...")) {
                    model.branchStartPoint = nil
                    model.showCreateBranchSheet = true
                }
            }
            Divider()
            Button(lang.t("复制分支名", "Copy Branch Name")) {
                model.copyToClipboard(branch.name, label: lang.t("已复制分支名", "Copied branch name"))
            }
        }
    }

    private func stashRow(_ stash: GitStash) -> some View {
        DrawerHoverRow(isActive: false) {
            HStack(spacing: 6.5) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0x8B5CF6))
                    .frame(width: 13)
                Text(stash.message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .lineLimit(1)
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onTapGesture {
            model.branchesSubTab = .stashes
            model.selectedTab = .branches
            Task { await model.selectStash(stash) }
        }
        .contextMenu {
            Button(lang.t("应用贮藏 (Apply)", "Apply Stash")) { Task { await model.applyStash(stash) } }
            Button(lang.t("弹出贮藏 (Pop)", "Pop Stash")) { Task { await model.popStash(stash) } }
            Divider()
            Button(lang.t("删除贮藏 (Drop)", "Drop Stash"), role: .destructive) { Task { await model.dropStash(stash) } }
        }
    }

    private func tagRow(_ tag: GitTag) -> some View {
        DrawerHoverRow(isActive: false) {
            HStack(spacing: 6.5) {
                Image(systemName: "tag.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0xF59E0B))
                    .frame(width: 13)
                Text(tag.name)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .lineLimit(1)
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contextMenu {
            Button(lang.t("推送标签", "Push Tag")) { Task { await model.pushTag(tag.name) } }
            Button(lang.t("复制标签名", "Copy Tag Name")) { model.copyToClipboard(tag.name, label: lang.t("已复制标签名", "Copied tag name")) }
            Divider()
            Button(lang.t("删除标签", "Delete Tag"), role: .destructive) { Task { await model.deleteTag(tag.name) } }
        }
    }
}

private struct DrawerHoverRow<Content: View>: View {
    let isActive: Bool
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var scheme
    @State private var isHovered = false

    var body: some View {
        content
            .background(
                isActive
                    ? Color(hex: 0x10B981).opacity(scheme == .dark ? 0.16 : 0.11)
                    : (isHovered ? GitXTheme.subtleFill(scheme: scheme) : Color.clear),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .onHover { isHovered = $0 }
    }
}
