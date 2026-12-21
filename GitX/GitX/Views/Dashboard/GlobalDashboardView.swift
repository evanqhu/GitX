import SwiftUI

struct GlobalDashboardView: View {
    @Environment(AppStore.self) private var store
    @Environment(WindowSession.self) private var session
    @Environment(\.colorScheme) private var scheme

    private let columns = [
        GridItem(.adaptive(minimum: 270, maximum: 400), spacing: 14)
    ]

    var body: some View {
        @Bindable var bindableStore = store

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Hero Banner
                GradientHeroBanner(accentIndex: 2) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text("今天")
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(DateDisplay.fullDateString(from: Date()))
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.2), in: Capsule())
                            }
                            Text(store.isBatchFetching ? store.batchProgressText : "统一掌控全部本地仓库状态、批量同步与年度提交脉络")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.84))
                        }

                        Spacer()

                        // Hero Quick Action Pills
                        HStack(spacing: 8) {
                            heroActionButton(
                                title: store.isBatchFetching ? "抓取中..." : "全部 Fetch",
                                icon: "arrow.triangle.2.circlepath",
                                highlighted: true,
                                disabled: store.isBatchFetching
                            ) {
                                Task { await store.fetchAllRepositories() }
                            }

                            if store.missingCount > 0 {
                                heroActionButton(
                                    title: "清理失效 (\(store.missingCount))",
                                    icon: "trash",
                                    highlighted: false
                                ) {
                                    store.cleanupMissingRepositories()
                                }
                            }

                            if SourcetreeImporter.canImport() {
                                heroActionButton(
                                    title: "导入 Sourcetree",
                                    icon: "square.and.arrow.down.on.square",
                                    highlighted: false
                                ) {
                                    store.showSourcetreeImportSheet = true
                                }
                            }

                            heroActionButton(
                                title: "扫描目录",
                                icon: "doc.text.magnifyingglass",
                                highlighted: false
                            ) {
                                store.showScanSheet = true
                            }
                        }
                    }
                } content: {
                    HStack(spacing: 12) {
                        HeroKPITile(
                            title: "全部仓库",
                            value: "\(store.repositories.count)",
                            subtitle: store.missingCount > 0 ? "\(store.missingCount) 个失效" : "全部正常"
                        )
                        HeroKPITile(
                            title: "有未提交改动",
                            value: "\(store.dirtyCount)",
                            subtitle: store.dirtyCount > 0 ? "待整理提交" : "工作区干净"
                        )
                        HeroKPITile(
                            title: "待推送提交",
                            value: "\(store.unpushedCount)",
                            subtitle: store.unpushedCount > 0 ? "领先远端" : "已同步"
                        )
                        HeroKPITile(
                            title: "今日提交",
                            value: "\(store.globalStats?.todayCommits ?? 0)",
                            subtitle: "连续 \(store.globalStats?.currentStreak ?? 0) 天"
                        )
                    }
                }

                // Compact Cross-Repo Heatmap Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(Color(hex: 0x39B87A))
                            Text("跨仓库提交热力图")
                                .font(.system(size: 14, weight: .semibold))
                            if let stats = store.globalStats {
                                Text("近一年共 \(stats.totalCommits) 次提交 · 活跃 \(stats.activeDays) 天")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                session.selectedDestination = .globalStats
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text("查看完整统计")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundStyle(Color(hex: 0x1E8E62))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0x39B87A).opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if store.isLoadingGlobalStats && store.globalStats == nil {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在汇总跨仓库提交记录...")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 92)
                    } else if let stats = store.globalStats, !stats.weeks.isEmpty {
                        ContributionHeatmapView(weeks: stats.weeks, compact: true)
                    } else {
                        Text("添加仓库后将自动生成跨仓库年度提交热力图")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 72)
                    }
                }
                .glassCard(cornerRadius: 20, padding: 16)

                // Filter bar + view toggle + search
                HStack(spacing: 12) {
                    GlassPillSegmentedControl(
                        options: RepoFilter.allCases,
                        selection: $bindableStore.activeFilter,
                        label: { "\($0.rawValue) (\(store.count(for: $0)))" }
                    )

                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        TextField("搜索仓库名称或路径...", text: $bindableStore.searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .frame(width: 190)
                        if !store.searchText.isEmpty {
                            Button {
                                store.searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6.5)
                    .background {
                        Capsule(style: .continuous)
                            .fill(GitXTheme.cardSurface(scheme: scheme))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                            }
                    }

                    Button {
                        store.settings.showCompactDashboard.toggle()
                        store.saveSettings()
                    } label: {
                        Image(systemName: store.settings.showCompactDashboard ? "square.grid.2x2" : "list.bullet")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 30)
                            .background(GitXTheme.cardSurface(scheme: scheme), in: Circle())
                            .overlay {
                                Circle().strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .help(store.settings.showCompactDashboard ? "切换为卡片网格" : "切换为紧凑列表")
                }

                // Repository Cards or Compact List
                if store.repositories.isEmpty {
                    emptyOnboardingCard
                } else if store.filteredRepositories.isEmpty {
                    Text("当前筛选条件下没有匹配的仓库")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .glassCard()
                } else if store.settings.showCompactDashboard {
                    LazyVStack(spacing: 8) {
                        ForEach(store.filteredRepositories) { repo in
                            compactRepoRow(repo)
                        }
                    }
                    .glassCard(cornerRadius: 20, padding: 10)
                } else {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(store.filteredRepositories) { repo in
                            DashboardRepoCardView(repo: repo, summary: store.statusSummaries[repo.id])
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 92) // Safe space for floating dock
        }
    }

    private var emptyOnboardingCard: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(GitXTheme.accentGradient(for: 1))
                    .frame(width: 58, height: 58)
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
            }
            Text("欢迎使用 GitX")
                .font(.system(size: 19, weight: .bold, design: .rounded))
            Text("你可以一键导入 Sourcetree 里现有的项目分组，也可以扫描代码目录或手动添加本地仓库。")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            HStack(spacing: 10) {
                if SourcetreeImporter.canImport() {
                    Button {
                        store.showSourcetreeImportSheet = true
                    } label: {
                        Label("一键导入 Sourcetree 仓库", systemImage: "square.and.arrow.down.on.square")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                Button {
                    store.showScanSheet = true
                } label: {
                    Label("扫描文件夹", systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                Button {
                    store.addLocalRepositoryPanel()
                } label: {
                    Label("添加本地仓库", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 42)
        .glassCard(cornerRadius: 22, padding: 24)
    }

    private func heroActionButton(
        title: String,
        icon: String,
        highlighted: Bool,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(highlighted ? Color(hex: 0xC2410C) : Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                Capsule(style: .continuous)
                    .fill(highlighted ? Color.white : Color.white.opacity(0.18))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(highlighted ? 0 : 0.3), lineWidth: 1)
                    }
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.65 : 1)
    }

    private func compactRepoRow(_ repo: SavedRepository) -> some View {
        let summary = store.statusSummaries[repo.id]
        return HStack(spacing: 12) {
            RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 28, cornerRadius: 8)
            Text(repo.name)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 160, alignment: .leading)
                .lineLimit(1)
            if let summary, !summary.isMissing {
                StatusBadgePill(text: summary.currentBranch, icon: "arrow.triangle.branch", tint: GitXTheme.accentColor(for: repo.accentIndex))
                Text(summary.lastCommitSubject ?? "")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if summary.totalDirtyCount > 0 {
                    StatusBadgePill(text: "改动 \(summary.totalDirtyCount)", tint: Color(hex: 0xF06A4E))
                }
                if summary.aheadCount > 0 {
                    StatusBadgePill(text: "↑\(summary.aheadCount)", tint: Color(hex: 0x3B82F6))
                }
                Text(DateDisplay.relativeString(from: summary.lastCommitDate))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(width: 68, alignment: .trailing)
            } else {
                StatusBadgePill(text: "已失效", tint: Color(hex: 0xF59E0B), filled: true)
                Spacer()
                Button("移除") { store.removeRepository(repo.id) }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(GitXTheme.subtleFill(scheme: scheme).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            session.selectedDestination = .repository(repo.id)
        }
    }

    private func quickIcon(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 24, height: 24)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct DashboardRepoCardView: View {
    let repo: SavedRepository
    let summary: RepositoryStatusSummary?
    @Environment(AppStore.self) private var store
    @Environment(WindowSession.self) private var session
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 11) {
                RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 38, cornerRadius: 11)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(repo.name)
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if repo.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(GitXTheme.accentColor(for: repo.accentIndex))
                        }
                    }
                    Text(repo.abbreviatedPath)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 4)

                if summary?.isMissing == true {
                    StatusBadgePill(text: "已失效", icon: "exclamationmark.triangle.fill", tint: Color(hex: 0xF59E0B), filled: true)
                } else if let summary {
                    StatusBadgePill(text: summary.currentBranch, icon: "arrow.triangle.branch", tint: GitXTheme.accentColor(for: repo.accentIndex))
                }
            }

            if let summary, !summary.isMissing {
                Text(summary.lastCommitSubject ?? "暂无提交记录")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if summary.conflictedCount > 0 {
                        StatusBadgePill(text: "冲突 \(summary.conflictedCount)", tint: Color(hex: 0xEF4444), filled: true)
                    }
                    if summary.totalDirtyCount > 0 {
                        StatusBadgePill(text: "改动 \(summary.totalDirtyCount)", tint: Color(hex: 0xF06A4E))
                    } else {
                        StatusBadgePill(text: "工作区干净", icon: "checkmark", tint: Color(hex: 0x10B981))
                    }
                    if summary.aheadCount > 0 {
                        StatusBadgePill(text: "↑\(summary.aheadCount)", tint: Color(hex: 0x3B82F6))
                    }
                    if summary.behindCount > 0 {
                        StatusBadgePill(text: "↓\(summary.behindCount)", tint: Color(hex: 0x8B5CF6))
                    }
                    Spacer()
                    Text(DateDisplay.relativeString(from: summary.lastCommitDate))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            } else {
                HStack {
                    Text("本地目录已移动或被删除")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(hex: 0xD97706))
                    Spacer()
                    Button("移除记录") {
                        store.removeRepository(repo.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
        .glassCard(cornerRadius: 18, padding: 15)
        .scaleEffect(isHovered ? 1.012 : 1.0)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture {
            session.selectedDestination = .repository(repo.id)
        }
        .overlay(alignment: .topTrailing) {
            if isHovered && summary?.isMissing != true {
                HStack(spacing: 4) {
                    quickIcon("arrow.down.circle", help: "Fetch") {
                        Task { await store.fetchSingleRepository(repo) }
                    }
                    quickIcon("folder", help: "Finder") {
                        store.openInFinder(repo)
                    }
                    quickIcon("terminal", help: "终端") {
                        store.openInTerminal(repo)
                    }
                }
                .padding(4)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(8)
                .transition(.opacity)
            }
        }
    }

    private func quickIcon(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 24, height: 24)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
