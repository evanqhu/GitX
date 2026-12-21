import SwiftUI

struct MainView: View {
    @Environment(AppStore.self) private var store
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 230, ideal: 262, max: 320)
            } detail: {
                ZStack {
                    AmbientCanvasBackground(accentIndex: activeAccentIndex)

                    Group {
                        switch store.selectedDestination {
                        case .dashboard:
                            GlobalDashboardView()
                        case .globalStats:
                            StatsDashboardView(mode: .global)
                        case let .repository(id):
                            if let repo = store.repositories.first(where: { $0.id == id }) {
                                RepositoryWorkspaceView(repository: repo, appStore: store)
                                    .id(repo.id)
                            } else {
                                GlobalDashboardView()
                            }
                        }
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
            }
            .navigationSplitViewStyle(.balanced)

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
