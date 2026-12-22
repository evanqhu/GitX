import AppKit
import SwiftUI

struct MainView: View {
    let session: WindowSession
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.appLanguage) private var lang
    @State private var sidebarWidth: CGFloat = 264
    @State private var dragStartWidth: CGFloat?

    var body: some View {
        @Bindable var bindableStore = store
        @Bindable var bindableSession = session

        ZStack {
            AmbientCanvasBackground(accentIndex: activeAccentIndex)

            HStack(spacing: 0) {
                if session.isSidebarVisible {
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
                    if !session.openTabRepoIds.isEmpty {
                        ActiveRepoTabBar()
                    }

                    ZStack {
                        Group {
                            switch session.selectedDestination {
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
                        .padding(.top, (!session.isSidebarVisible && session.openTabRepoIds.isEmpty) ? 28 : 0)

                        if !session.isSidebarVisible {
                            VStack {
                                HStack {
                                    Button {
                                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                            session.isSidebarVisible = true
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
                                    .help(lang.t("展开侧边栏 (⌘\\)", "Show Sidebar (⌘\\)"))
                                    .padding(.leading, 78)
                                    .padding(.top, session.openTabRepoIds.isEmpty ? 10 : -36)

                                    Button {
                                        openWindow(id: "settings-window")
                                        NSApp.activate(ignoringOtherApps: true)
                                    } label: {
                                        Image(systemName: "gearshape")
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
                                    .help(lang.t("设置 (⌘,)", "Settings (⌘,)"))
                                    .padding(.top, session.openTabRepoIds.isEmpty ? 10 : -36)

                                    Spacer()
                                }
                                Spacer()
                            }
                            .zIndex(10)
                        }

                        // OfferLoop-style floating glass dock only on global overview / stats views
                        if session.selectedDestination == .dashboard || session.selectedDestination == .globalStats {
                            VStack {
                                Spacer()
                                FloatingGlassDock(selection: $bindableSession.selectedDestination) {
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

            if let drag = store.activeTabDrag,
               drag.hoveredTargetSessionId == session.id,
               drag.sourceSessionId != session.id {
                let draggedName = store.repositories.first(where: { $0.id == drag.repoId })?.name ?? lang.t("仓库", "Repository")
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(hex: 0x3B82F6), lineWidth: 2.5)
                    .padding(3)
                    .overlay(alignment: .top) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.to.line.compact")
                                .font(.system(size: 11, weight: .bold))
                            Text(lang.t("松手将「\(draggedName)」移入此窗口", "Drop to move \"\(draggedName)\" into this window"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color(hex: 0x3B82F6), in: Capsule(style: .continuous))
                        .shadow(color: Color(hex: 0x3B82F6).opacity(0.35), radius: 10, x: 0, y: 4)
                        .padding(.top, 52)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(25)
            }

            if session.showQuickSwitcher {
                QuickSwitcherOverlay()
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(20)
            }

            if session.isPrimary, let toast = store.toast {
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
        .background(WindowAccessor(sessionId: session.id, store: store))
        .sheet(isPresented: session.isPrimary ? $bindableStore.showCloneSheet : .constant(false)) {
            CloneRepoSheet()
        }
        .sheet(isPresented: session.isPrimary ? $bindableStore.showScanSheet : .constant(false)) {
            ScanReposSheet()
        }
        .sheet(isPresented: session.isPrimary ? $bindableStore.showSourcetreeImportSheet : .constant(false)) {
            SourcetreeImportSheet()
        }
        .sheet(isPresented: session.isPrimary ? $bindableStore.showNewGroupSheet : .constant(false)) {
            NewGroupSheet()
        }
        .task {
            if session.isPrimary {
                await store.bootstrap()
            }
        }
        .onDisappear {
            if !session.isPrimary {
                store.unregisterSecondarySession(session.id)
            }
        }
    }

    private var activeAccentIndex: Int {
        if case let .repository(id) = session.selectedDestination,
           let repo = store.repositories.first(where: { $0.id == id }) {
            return repo.accentIndex
        }
        if session.selectedDestination == .globalStats {
            return 3
        }
        return 2
    }
}

private final class WindowAccessorNSView: NSView {
    var onWindowAttached: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            onWindowAttached?(window)
        }
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let sessionId: UUID
    let store: AppStore

    func makeNSView(context: Context) -> WindowAccessorNSView {
        let view = WindowAccessorNSView()
        view.onWindowAttached = { window in
            store.registerWindow(window, for: sessionId)
        }
        DispatchQueue.main.async {
            if let window = view.window {
                store.registerWindow(window, for: sessionId)
            }
        }
        return view
    }

    func updateNSView(_ nsView: WindowAccessorNSView, context: Context) {
        nsView.onWindowAttached = { window in
            store.registerWindow(window, for: sessionId)
        }
        DispatchQueue.main.async {
            if let window = nsView.window {
                store.registerWindow(window, for: sessionId)
            }
        }
    }
}
