import AppKit
import SwiftUI

struct ScanReposSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var rootPath = (NSHomeDirectory() as NSString).appendingPathComponent("Code")
    @State private var discovered: [String] = []
    @State private var selectedPaths: Set<String> = []
    @State private var isScanning = false
    @State private var hasScanned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                RepoAvatarBadge(name: "S", accentIndex: 3, size: 32, cornerRadius: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text("扫描文件夹批量导入")
                        .font(.system(size: 16, weight: .bold))
                    Text("递归查找目录下的 Git 仓库（最多 3 层深度）")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                TextField("目录路径", text: $rootPath)
                    .textFieldStyle(.roundedBorder)
                Button("选择...") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        rootPath = url.path
                        scan()
                    }
                }
                Button(isScanning ? "扫描中..." : "开始扫描") {
                    scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isScanning)
            }

            if discovered.isEmpty {
                VStack(spacing: 6) {
                    Text(hasScanned ? "未发现新的 Git 仓库" : "点击“开始扫描”查找本地项目")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .glassCard(cornerRadius: 12, padding: 12)
            } else {
                List(discovered, id: \.self) { path in
                    let isSelected = selectedPaths.contains(path)
                    let existing = store.repositories.contains {
                        URL(fileURLWithPath: $0.path).standardizedFileURL.path == URL(fileURLWithPath: path).standardizedFileURL.path
                    }
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { isSelected },
                            set: { on in
                                if on { selectedPaths.insert(path) } else { selectedPaths.remove(path) }
                            }
                        ))
                        .toggleStyle(.checkbox)
                        .disabled(existing)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text((path as NSString).lastPathComponent)
                                    .font(.system(size: 12.5, weight: .semibold))
                                if existing {
                                    StatusBadgePill(text: "已添加", tint: .secondary)
                                }
                            }
                            Text(path)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                .frame(minHeight: 240)
            }

            HStack {
                if !discovered.isEmpty {
                    Button("全选未添加") {
                        let existingSet = Set(store.repositories.map { URL(fileURLWithPath: $0.path).standardizedFileURL.path })
                        selectedPaths = Set(discovered.filter { !existingSet.contains(URL(fileURLWithPath: $0).standardizedFileURL.path) })
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }
                Button("导入所选 (\(selectedPaths.count))") {
                    Task {
                        let items = selectedPaths.sorted().map { path in
                            SourcetreeImportItem(
                                name: (path as NSString).lastPathComponent,
                                path: path,
                                groupName: nil,
                                existsOnDisk: true
                            )
                        }
                        await store.importRepositories(items)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedPaths.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private func scan() {
        isScanning = true
        hasScanned = true
        let target = rootPath
        Task.detached {
            let found = GitService.scanForRepositories(in: target, maxDepth: 3)
            await MainActor.run {
                discovered = found
                let existingSet = Set(store.repositories.map { URL(fileURLWithPath: $0.path).standardizedFileURL.path })
                selectedPaths = Set(found.filter { !existingSet.contains(URL(fileURLWithPath: $0).standardizedFileURL.path) })
                isScanning = false
            }
        }
    }
}
