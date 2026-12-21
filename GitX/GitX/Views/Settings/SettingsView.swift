import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var gitVersionText = "检测中..."
    @State private var gitPathText = ""
    @State private var testResultText: String?
    @State private var isTestingAI = false

    var body: some View {
        @Bindable var bindableStore = store

        TabView {
            // General
            Form {
                Section("外观与体验") {
                    Picker("主题模式", selection: $bindableStore.settings.themeMode) {
                        ForEach(AppThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .onChange(of: store.settings.themeMode) { _, _ in store.saveSettings() }

                    Toggle("自动监听本地文件改动并刷新（FSEvents）", isOn: $bindableStore.settings.autoRefreshEnabled)
                        .onChange(of: store.settings.autoRefreshEnabled) { _, _ in store.saveSettings() }
                }

                Section("Git 环境") {
                    LabeledContent("Git 路径", value: gitPathText.isEmpty ? "未检测到" : gitPathText)
                    LabeledContent("Git 版本", value: gitVersionText)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("通用", systemImage: "gearshape")
            }

            // AI Commit Assistant
            Form {
                Section("AI 自动生成提交信息") {
                    Toggle("启用 AI 提交信息助手", isOn: $bindableStore.settings.aiConfig.isEnabled)
                        .onChange(of: store.settings.aiConfig.isEnabled) { _, _ in store.saveSettings() }

                    Picker("服务预设", selection: $bindableStore.settings.aiConfig.preset) {
                        ForEach(AIProviderPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    .onChange(of: store.settings.aiConfig.preset) { _, newPreset in
                        store.settings.aiConfig.baseURL = newPreset.defaultBaseURL
                        store.settings.aiConfig.model = newPreset.defaultModel
                        store.saveSettings()
                    }

                    TextField("Base URL", text: $bindableStore.settings.aiConfig.baseURL)
                        .onChange(of: store.settings.aiConfig.baseURL) { _, _ in store.saveSettings() }

                    TextField("模型名称", text: $bindableStore.settings.aiConfig.model)
                        .onChange(of: store.settings.aiConfig.model) { _, _ in store.saveSettings() }

                    SecureField("API Key（Ollama 本地可留空）", text: $bindableStore.settings.aiConfig.apiKey)
                        .onChange(of: store.settings.aiConfig.apiKey) { _, _ in store.saveSettings() }

                    HStack {
                        Button(isTestingAI ? "测试中..." : "测试连接") {
                            Task { await testAIConnection() }
                        }
                        .disabled(isTestingAI)
                        if let testResultText {
                            Text(testResultText)
                                .font(.system(size: 11.5))
                                .foregroundStyle(testResultText.hasPrefix("连接成功") ? Color(hex: 0x10B981) : Color(hex: 0xEF4444))
                                .lineLimit(2)
                        }
                    }
                }

                Section("System Prompt") {
                    TextEditor(text: $bindableStore.settings.aiConfig.systemPrompt)
                        .font(.system(size: 11.5))
                        .frame(height: 110)
                        .onChange(of: store.settings.aiConfig.systemPrompt) { _, _ in store.saveSettings() }
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("AI 助手", systemImage: "sparkles")
            }
        }
        .frame(width: 540, height: 420)
        .task {
            gitPathText = await GitRunner.shared.gitPath ?? ""
            gitVersionText = await GitRunner.shared.versionString()
        }
    }

    private func testAIConnection() async {
        isTestingAI = true
        testResultText = nil
        defer { isTestingAI = false }
        do {
            let reply = try await AICommitService.testConnection(config: store.settings.aiConfig)
            testResultText = "连接成功：\(reply.prefix(40))"
        } catch {
            testResultText = "失败：\(error.localizedDescription)"
        }
    }
}
