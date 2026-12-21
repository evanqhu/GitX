import SwiftUI

@main
struct GitXApp: App {
    @State private var store = AppStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            MainView(session: store.primarySession)
                .environment(store)
                .environment(store.primarySession)
                .preferredColorScheme(store.settings.themeMode.colorScheme)
                .frame(minWidth: 1020, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建窗口") {
                    let newId = store.openNewWindow(with: nil)
                    openWindow(id: "workspace-window", value: newId)
                }
                .keyboardShortcut("n", modifiers: .command)

                Divider()

                Button("添加本地仓库...") {
                    store.addLocalRepositoryPanel()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Button("从 URL 克隆...") {
                    store.showCloneSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("扫描文件夹...") {
                    store.showScanSheet = true
                }
            }

            CommandMenu("导航") {
                Button("快速切换仓库...") {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        store.activeSession.showQuickSwitcher.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("全局总览") {
                    store.activeSession.selectedDestination = .dashboard
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("数据统计") {
                    store.activeSession.selectedDestination = .globalStats
                }
                .keyboardShortcut("2", modifiers: .command)

                Divider()

                Button("切换侧边栏") {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        store.activeSession.isSidebarVisible.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button("切换深色 / 浅色模式") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.toggleDarkMode()
                    }
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button("显示/隐藏分支栏") {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                        store.showRepoRefDrawer.toggle()
                    }
                }
                .keyboardShortcut("b", modifiers: [.command, .option])

                Divider()

                Button("切换上一个仓库") {
                    store.switchToPreviousRepository()
                }
                .keyboardShortcut(.tab, modifiers: .control)

                Button("上一个活跃标签") {
                    store.selectAdjacentOpenTab(delta: -1)
                }
                .keyboardShortcut("[", modifiers: [.command, .shift])

                Button("下一个活跃标签") {
                    store.selectAdjacentOpenTab(delta: 1)
                }
                .keyboardShortcut("]", modifiers: [.command, .shift])

                Button("关闭当前仓库标签") {
                    if case let .repository(id) = store.activeSession.selectedDestination {
                        store.closeTab(id, in: store.activeSession)
                    }
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])

                Divider()

                Button("文件状态") { store.selectActiveWorkspaceTab(.changes) }
                    .keyboardShortcut("1", modifiers: .option)
                Button("提交历史") { store.selectActiveWorkspaceTab(.history) }
                    .keyboardShortcut("2", modifiers: .option)
                Button("分支贮藏") { store.selectActiveWorkspaceTab(.branches) }
                    .keyboardShortcut("3", modifiers: .option)
                Button("仓库统计") { store.selectActiveWorkspaceTab(.stats) }
                    .keyboardShortcut("4", modifiers: .option)

                Divider()

                Button("刷新所有仓库状态") {
                    Task { await store.refreshAllStatuses() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("一键全部 Fetch") {
                    Task { await store.fetchAllRepositories() }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            }
        }

        WindowGroup(id: "workspace-window", for: UUID.self) { $sessionId in
            SecondaryWindowRoot(sessionId: sessionId)
                .environment(store)
                .preferredColorScheme(store.settings.themeMode.colorScheme)
                .frame(minWidth: 900, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 780)

        Settings {
            SettingsView()
                .environment(store)
                .preferredColorScheme(store.settings.themeMode.colorScheme)
        }
    }
}

private struct SecondaryWindowRoot: View {
    let sessionId: UUID?
    @Environment(AppStore.self) private var store

    var body: some View {
        let resolvedSession = sessionId.flatMap { store.session(for: $0) } ?? store.primarySession
        MainView(session: resolvedSession)
            .environment(resolvedSession)
    }
}
