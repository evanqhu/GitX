import SwiftUI

struct QuickSwitcherOverlay: View {
    @Environment(AppStore.self) private var store
    @Environment(WindowSession.self) private var session
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appLanguage) private var lang
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var matches: [SavedRepository] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return store.repositories }
        return store.repositories.filter { $0.name.lowercased().contains(q) || $0.path.lowercased().contains(q) }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(scheme == .dark ? 0.5 : 0.25)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField(lang.t("快速跳转到仓库...", "Jump to repository..."), text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .focused($searchFocused)
                        .onSubmit {
                            if let first = matches.first {
                                session.selectedDestination = .repository(first.id)
                                close()
                            }
                        }
                    Button {
                        close()
                    } label: {
                        Text("ESC")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 4) {
                        Button {
                            session.selectedDestination = .dashboard
                            close()
                        } label: {
                            switcherActionRow(title: lang.t("全局总览", "Overview"), subtitle: lang.t("所有仓库状态与批量操作", "All repository statuses and batch actions"), icon: "square.grid.2x2.fill", tint: Color(hex: 0x4A8EF7))
                        }
                        .buttonStyle(.plain)

                        Button {
                            session.selectedDestination = .globalStats
                            close()
                        } label: {
                            switcherActionRow(title: lang.t("数据统计", "Statistics"), subtitle: lang.t("跨仓库年度热力图与趋势", "Cross-repo yearly heatmap and trends"), icon: "chart.bar.xaxis", tint: Color(hex: 0x39B87A))
                        }
                        .buttonStyle(.plain)

                        if !matches.isEmpty {
                            Divider().padding(.vertical, 4)
                            ForEach(matches) { repo in
                                let summary = store.statusSummaries[repo.id]
                                Button {
                                    session.selectedDestination = .repository(repo.id)
                                    close()
                                } label: {
                                    HStack(spacing: 10) {
                                        RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 26, cornerRadius: 7, imagePath: store.iconPath(for: repo))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(repo.name)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.primary)
                                            Text(repo.abbreviatedPath)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if let summary, !summary.isMissing {
                                            StatusBadgePill(text: summary.currentBranch, tint: GitXTheme.accentColor(for: repo.accentIndex))
                                            if summary.totalDirtyCount > 0 {
                                                StatusBadgePill(text: "\(summary.totalDirtyCount)", tint: Color(hex: 0xF06A4E), filled: true)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .contentShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(10)
                }
                .frame(maxHeight: 360)
            }
            .frame(width: 540)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.24), radius: 30, x: 0, y: 14)
            .padding(.top, 90)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            searchFocused = true
        }
        .onExitCommand {
            close()
        }
    }

    private func switcherActionRow(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(tint.opacity(0.15))
                    .frame(width: 26, height: 26)
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.16)) {
            session.showQuickSwitcher = false
        }
    }
}
