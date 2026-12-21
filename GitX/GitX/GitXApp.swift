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
