import SwiftUI

struct MainView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var sidebarWidth: CGFloat = 264
    @State private var dragStartWidth: CGFloat?

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            AmbientCanvasBackground(accentIndex: activeAccentIndex)

            HStack(spacing: 0) {
                if store.isSidebarVisible {
                    SidebarView()
                        .frame(width: sidebarWidth)
                        .transition(.move(edge: .leading).combined(with: .opacity))

                    // Crisp hairline divider with interactive resize handle
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: 6)
                        .overlay {
                            Rectangle()
                                .fill(GitXTheme.cardBorder(scheme: scheme))
                                .frame(width: 1)
                        }
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            if hovering {
                                NSCursor.resizeLeftRight.push()
                            } else {
                                NSCursor.pop()
                            }
                        }
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    let base = dragStartWidth ?? sidebarWidth
                                    if dragStartWidth == nil {
                                        dragStartWidth = sidebarWidth
                                    }
                                    sidebarWidth = min(340, max(228, base + value.translation.width))
                                }
                                .onEnded { _ in
                                    dragStartWidth = nil
                                }
                        )
                        .padding(.horizontal, -3)
                        .zIndex(5)
                }

                VStack(spacing: 0) {
                    if !store.openTabRepoIds.isEmpty {
                        ActiveRepoTabBar()
                    }

                    ZStack {
                        Group {
                            switch store.selectedDestination {
                            case .dashboard:
                                GlobalDashboardView()
                            case .globalStats:
                                StatsDashboardView(mode: .global)
                            case let .repository(id):
                                if let repo = store.repositories.first(where: { $0.id == id }) {
                                    RepositoryWorkspaceView(model: store.workspaceModel(for: repo))
                                        .id(repo.id)
                                } else {
                                    GlobalDashboardView()
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, (!store.isSidebarVisible && store.openTabRepoIds.isEmpty) ? 28 : 0)

                        if !store.isSidebarVisible {
                            VStack {
                                HStack {
                                    Button {
                                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                            store.isSidebarVisible = true
                                        }
                                    } label: {
                                        Image(systemName: "sidebar.left")
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 28, height: 28)
                                            .background(GitXTheme.cardSurface(scheme: scheme), in: Circle())
                                            .overlay {
                                                Circle()
                                                    .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                                            }
                                            .shadow(color: Color.black.opacity(scheme == .dark ? 0.25 : 0.08), radius: 6, x: 0, y: 2)
                                    }
                                    .buttonStyle(.plain)
                                    .help("展开侧边栏 (⌘\\)")
                                    .padding(.leading, 78)
                                    .padding(.top, store.openTabRepoIds.isEmpty ? 10 : -34)
                                    Spacer()
                                }
                                Spacer()
                            }
                            .zIndex(10)
                        }

                        // OfferLoop-style floating glass dock only on global overview / stats views
                        if store.selectedDestination == .dashboard || store.selectedDestination == .globalStats {
                            VStack {
                                Spacer()
                                FloatingGlassDock(selection: $bindableStore.selectedDestination) {
                                    store.addLocalRepositoryPanel()
                                }
                                .padding(.bottom, 18)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(edges: .top)

            if store.showQuickSwitcher {
                QuickSwitcherOverlay()
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(20)
            }

            if let toast = store.toast {
                VStack {
                    ToastOverlay(toast: toast)
                        .padding(.top, 16)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
                .zIndex(30)
            }
        }
        .sheet(isPresented: $bindableStore.showCloneSheet) {
            CloneRepoSheet()
        }
        .sheet(isPresented: $bindableStore.showScanSheet) {
            ScanReposSheet()
        }
        .sheet(isPresented: $bindableStore.showSourcetreeImportSheet) {
            SourcetreeImportSheet()
        }
        .sheet(isPresented: $bindableStore.showNewGroupSheet) {
            NewGroupSheet()
        }
        .task {
            await store.bootstrap()
        }
    }

    private var activeAccentIndex: Int {
        if case let .repository(id) = store.selectedDestination,
           let repo = store.repositories.first(where: { $0.id == id }) {
            return repo.accentIndex
        }
        if store.selectedDestination == .globalStats {
            return 3
        }
        return 2
    }
}
