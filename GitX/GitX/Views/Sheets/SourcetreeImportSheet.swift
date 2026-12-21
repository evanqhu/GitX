import SwiftUI

struct SourcetreeImportSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var items: [SourcetreeImportItem] = []
    @State private var selectedPaths: Set<String> = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var includeMissing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                RepoAvatarBadge(name: "S", accentIndex: 1, size: 32, cornerRadius: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text("从 Sourcetree 一键导入")
                        .font(.system(size: 16, weight: .bold))
                    Text("自动读取 Sourcetree 的仓库与文件夹分组配置，保留原目录结构")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: 0xEF4444))
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else if isLoading {
                ProgressView("正在解析 Sourcetree 配置...")
                    .frame(maxWidth: .infinity, minHeight: 180)
            } else if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 24))
                        .foregroundStyle(.tertiary)
                    Text("未在 Sourcetree 配置中检测到仓库")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                HStack {
                    Toggle("显示并允许勾选已失效路径", isOn: $includeMissing)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11.5))
                    Spacer()
                    Text("共发现 \(items.count) 个仓库")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                List(displayedItems) { item in
                    let isSelected = selectedPaths.contains(item.path)
                    let existing = store.repositories.contains {
                        URL(fileURLWithPath: $0.path).standardizedFileURL.path == URL(fileURLWithPath: item.path).standardizedFileURL.path
                    }
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { isSelected },
                            set: { on in
                                if on { selectedPaths.insert(item.path) } else { selectedPaths.remove(item.path) }
                            }
                        ))
                        .toggleStyle(.checkbox)
                        .disabled(existing)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.name)
                                    .font(.system(size: 12.5, weight: .semibold))
                                if let groupName = item.groupName {
                                    StatusBadgePill(text: groupName, icon: "folder", tint: Color(hex: 0x4A8EF7))
                                }
                                if !item.existsOnDisk {
                                    StatusBadgePill(text: "路径失效", tint: Color(hex: 0xF59E0B), filled: true)
                                }
                                if existing {
                                    StatusBadgePill(text: "已导入", tint: .secondary)
                                }
                            }
                            Text(item.path)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                .frame(minHeight: 280)
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("导入所选 (\(selectedPaths.count))") {
                    Task {
                        let chosen = items.filter { selectedPaths.contains($0.path) }
                        await store.importRepositories(chosen)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedPaths.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 600)
        .task {
            isLoading = true
            defer { isLoading = false }
            do {
                let loaded = try SourcetreeImporter.loadItems()
                items = loaded
                let existing = Set(store.repositories.map { URL(fileURLWithPath: $0.path).standardizedFileURL.path })
                selectedPaths = Set(loaded.filter { $0.existsOnDisk && !existing.contains(URL(fileURLWithPath: $0.path).standardizedFileURL.path) }.map(\.path))
            } catch {
                errorMessage = "读取 Sourcetree 配置失败：\(error.localizedDescription)"
            }
        }
    }

    private var displayedItems: [SourcetreeImportItem] {
        includeMissing ? items : items.filter(\.existsOnDisk)
    }
}
