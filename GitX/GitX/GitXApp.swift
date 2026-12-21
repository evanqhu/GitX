import SwiftUI

@main
struct GitXApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .preferredColorScheme(store.settings.themeMode.colorScheme)
                .frame(minWidth: 1020, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(replacing: .newItem) {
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
                        store.showQuickSwitcher.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("全局总览") {
                    store.selectedDestination = .dashboard
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("数据统计") {
                    store.selectedDestination = .globalStats
                }
                .keyboardShortcut("2", modifiers: .command)

                Divider()

                Button("切换侧边栏") {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        store.isSidebarVisible.toggle()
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
                    if case let .repository(id) = store.selectedDestination {
                        store.closeTab(id)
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

        Settings {
            SettingsView()
                .environment(store)
                .preferredColorScheme(store.settings.themeMode.colorScheme)
        }
    }
}
