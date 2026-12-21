import SwiftUI

struct ActiveRepoTabBar: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    private var openRepos: [SavedRepository] {
        store.openTabRepoIds.compactMap { id in
            store.repositories.first { $0.id == id }
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(openRepos) { repo in
                        ActiveRepoTabChip(
                            repo: repo,
                            summary: store.statusSummaries[repo.id],
                            isActive: store.selectedDestination == .repository(repo.id),
                            isPinned: store.pinnedTabRepoIds.contains(repo.id)
                        )
                    }
                }
                .padding(.vertical, 2)
            }

            if openRepos.count >= 2 {
                Button {
                    store.switchToPreviousRepository()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                        if let prevName = store.previousRepositoryName {
                            Text(prevName)
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                                .frame(maxWidth: 90, alignment: .leading)
                        }
                        Text("⌃Tab")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(GitXTheme.subtleFill(scheme: scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("在最近两个项目间快速切换 (⌃Tab)")
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.leading, store.isSidebarVisible ? 16 : 114)
        .padding(.trailing, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background {
            Rectangle()
                .fill(GitXTheme.cardSurface(scheme: scheme).opacity(scheme == .dark ? 0.55 : 0.6))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(GitXTheme.cardBorder(scheme: scheme))
                        .frame(height: 1)
                }
        }
    }
}

private struct ActiveRepoTabChip: View {
    let repo: SavedRepository
    let summary: RepositoryStatusSummary?
    let isActive: Bool
    let isPinned: Bool

    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var isHovered = false

    private var accent: Color {
        GitXTheme.accentColor(for: repo.accentIndex)
    }

    var body: some View {
        HStack(spacing: 6) {
            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(accent)
            }

            RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 16, cornerRadius: 4.5)

            Text(repo.name)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? .primary : .secondary)
                .lineLimit(1)

            if let summary, !summary.isMissing {
                if summary.aheadCount > 0 {
                    Text("↑\(summary.aheadCount)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x3B82F6))
                }
                if summary.totalDirtyCount > 0 {
                    Text("\(summary.totalDirtyCount)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Color(hex: 0xF06A4E), in: Capsule())
                }
            }

            if !isPinned && (isHovered || isActive) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        store.closeTab(repo.id)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                        .background(GitXTheme.subtleFill(scheme: scheme), in: Circle())
                }
                .buttonStyle(.plain)
                .help("关闭标签 (⌘⇧W)")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background {
            Capsule(style: .continuous)
                .fill(
                    isActive
                        ? GitXTheme.cardSurface(scheme: scheme)
                        : (isHovered ? GitXTheme.subtleFill(scheme: scheme) : Color.clear)
                )
                .overlay {
                    if isActive {
                        Capsule(style: .continuous)
                            .strokeBorder(accent.opacity(scheme == .dark ? 0.5 : 0.35), lineWidth: 1)
                    } else if isHovered {
                        Capsule(style: .continuous)
                            .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                    }
                }
                .shadow(
                    color: isActive ? Color.black.opacity(scheme == .dark ? 0.25 : 0.06) : .clear,
                    radius: 4,
                    x: 0,
                    y: 1
                )
        }
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Capsule())
        .onHover { isHovered = $0 }
        .onTapGesture {
            store.openRepository(repo.id)
        }
        .contextMenu {
            Button(isPinned ? "取消固定标签" : "固定标签") {
                store.togglePinTab(repo.id)
            }
            Divider()
            Button("关闭标签") {
                store.closeTab(repo.id)
            }
            Button("关闭其他标签") {
                store.closeOtherTabs(keeping: repo.id)
            }
            Button("关闭全部未固定标签") {
                store.closeAllUnpinnedTabs()
            }
        }
    }
}
