import SwiftUI

struct BranchesStashesView: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                GlassPillSegmentedControl(
                    options: BranchesSubTab.allCases,
                    selection: $model.branchesSubTab,
                    label: { tab in
                        switch tab {
                        case .branches: return "分支 (\(model.branches.count))"
                        case .stashes: return "贮藏 (\(model.stashes.count))"
                        case .tags: return "标签 (\(model.tags.count))"
                        case .remotes: return "远端 (\(model.remotes.count))"
                        }
                    }
                )
                Spacer()

                switch model.branchesSubTab {
                case .branches:
                    Button {
                        Task { await model.cleanMergedBranches() }
                    } label: {
                        Label("清理已合并分支", systemImage: "sparkles")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        model.branchStartPoint = nil
                        model.showCreateBranchSheet = true
                    } label: {
                        Label("新建分支", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                case .stashes:
                    Button {
                        model.showSaveStashSheet = true
                    } label: {
                        Label("新建贮藏", systemImage: "archivebox.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                case .tags:
                    Button {
                        model.tagTargetHash = nil
                        model.showCreateTagSheet = true
                    } label: {
                        Label("新建标签", systemImage: "tag.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                case .remotes:
                    Button {
                        model.showRepoSettingsSheet = true
                    } label: {
                        Label("管理远端与设置", systemImage: "gearshape")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 16)

            Group {
                switch model.branchesSubTab {
                case .branches:
                    branchesContent
                case .stashes:
                    stashesContent
                case .tags:
                    tagsContent
                case .remotes:
                    remotesContent
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .task {
            await model.loadBranchesAndMeta()
        }
    }

    private var branchesContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("本地分支 (\(model.localBranches.count))")
                        .font(.system(size: 13, weight: .semibold))
                    ForEach(model.localBranches) { branch in
                        branchRow(branch)
                    }
                }
                .glassCard(cornerRadius: 18, padding: 14)

                if !model.remoteBranches.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("远程分支 (\(model.remoteBranches.count))")
                            .font(.system(size: 13, weight: .semibold))
                        ForEach(model.remoteBranches) { branch in
                            branchRow(branch)
                        }
                    }
                    .glassCard(cornerRadius: 18, padding: 14)
                }
            }
        }
    }

    private func branchRow(_ branch: GitBranch) -> some View {
        HStack(spacing: 10) {
            Image(systemName: branch.isRemote ? "cloud" : (branch.isCurrent ? "checkmark.circle.fill" : "arrow.triangle.branch"))
                .font(.system(size: 13))
                .foregroundStyle(branch.isCurrent ? Color(hex: 0x10B981) : (branch.isRemote ? Color(hex: 0x8B5CF6) : .secondary))
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(branch.name)
                        .font(.system(size: 12.5, weight: branch.isCurrent ? .bold : .medium))
                    if branch.isCurrent {
                        StatusBadgePill(text: "当前", tint: Color(hex: 0x10B981), filled: true)
                    }
                    if branch.ahead > 0 {
                        StatusBadgePill(text: "↑\(branch.ahead)", tint: Color(hex: 0x3B82F6))
                    }
                    if branch.behind > 0 {
                        StatusBadgePill(text: "↓\(branch.behind)", tint: Color(hex: 0x8B5CF6))
                    }
                }
                Text("\(branch.lastCommitHash) · \(branch.lastCommitSubject)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(DateDisplay.relativeString(from: branch.lastCommitDate))
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)

            if !branch.isCurrent {
                Button("切换") {
                    Task { await model.checkoutBranch(branch.name) }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button("合并到当前") {
                    Task { await model.mergeBranch(branch.name) }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                if !branch.isRemote {
                    Button {
                        Task { await model.deleteBranch(branch.name) }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: 0xEF4444))
                    }
                    .buttonStyle(.plain)
                    .help("删除本地分支")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(GitXTheme.subtleFill(scheme: scheme).opacity(branch.isCurrent ? 0.9 : 0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var stashesContent: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 8) {
                if model.stashes.isEmpty {
                    Text("当前没有保存的贮藏")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(model.stashes) { stash in
                                let isSelected = model.selectedStash?.ref == stash.ref
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(stash.ref)
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Color(hex: 0x8B5CF6))
                                        Spacer()
                                        Text(DateDisplay.relativeString(from: stash.date))
                                            .font(.system(size: 10))
                                            .foregroundStyle(.tertiary)
                                    }
                                    Text(stash.message)
                                        .font(.system(size: 12, weight: .medium))
                                        .lineLimit(2)
                                    HStack(spacing: 6) {
                                        Button("应用") { Task { await model.applyStash(stash) } }
                                            .buttonStyle(.bordered).controlSize(.mini)
                                        Button("弹出") { Task { await model.popStash(stash) } }
                                            .buttonStyle(.borderedProminent).controlSize(.mini)
                                        Spacer()
                                        Button(role: .destructive) {
                                            Task { await model.dropStash(stash) }
                                        } label: {
                                            Image(systemName: "trash").font(.system(size: 11))
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(Color(hex: 0xEF4444))
                                    }
                                }
                                .padding(10)
                                .background(
                                    isSelected ? GitXTheme.accentColor(for: model.repository.accentIndex).opacity(0.14) : GitXTheme.subtleFill(scheme: scheme).opacity(0.55),
                                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    Task { await model.selectStash(stash) }
                                }
                            }
                        }
                    }
                }
            }
            .glassCard(cornerRadius: 16, padding: 12)
            .frame(minWidth: 260, idealWidth: 320, maxWidth: 420)

            DiffView(
                files: model.selectedStashDiffFiles,
                headerTitle: model.selectedStash.map { "\($0.ref) · \($0.message)" },
                mode: .readOnly
            )
            .padding(.leading, 8)
            .frame(minWidth: 400)
        }
    }

    private var tagsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if model.tags.isEmpty {
                    Text("暂无标签")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    ForEach(model.tags) { tag in
                        HStack(spacing: 10) {
                            Image(systemName: "tag.fill")
                                .foregroundStyle(Color(hex: 0xF59E0B))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(tag.name)
                                        .font(.system(size: 12.5, weight: .bold))
                                    Text(tag.targetHash)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                if !tag.message.isEmpty {
                                    Text(tag.message)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Text(DateDisplay.relativeString(from: tag.date))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                            Button("推送") {
                                Task { await model.pushTag(tag.name) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            Button {
                                Task { await model.deleteTag(tag.name) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color(hex: 0xEF4444))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(GitXTheme.subtleFill(scheme: scheme).opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .glassCard(cornerRadius: 18, padding: 14)
        }
    }

    private var remotesContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if model.remotes.isEmpty {
                    Text("尚未配置远程仓库")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    ForEach(model.remotes) { remote in
                        HStack(spacing: 12) {
                            Image(systemName: "globe")
                                .font(.system(size: 15))
                                .foregroundStyle(Color(hex: 0x3B82F6))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(remote.name)
                                    .font(.system(size: 13, weight: .bold))
                                Text(remote.fetchURL)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                            Spacer()
                            Button("复制地址") {
                                model.copyToClipboard(remote.fetchURL, label: "已复制远端地址")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Button("在浏览器打开") {
                                if let url = GitService.convertRemoteToWebURL(remote.fetchURL) {
                                    NSWorkspace.shared.open(url)
                                } else {
                                    store.showToast("无法转换为网页地址", isError: true)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(12)
                        .background(GitXTheme.subtleFill(scheme: scheme).opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            .glassCard(cornerRadius: 18, padding: 14)
        }
    }
}
