import AppKit
import SwiftUI

struct ScanReposSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var lang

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
                    Text(lang.t("扫描文件夹批量导入", "Scan Folder to Import"))
                        .font(.system(size: 16, weight: .bold))
                    Text(lang.t("递归查找目录下的 Git 仓库（最多 3 层深度）", "Recursively search for Git repositories (up to 3 levels deep)"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                TextField(lang.t("目录路径", "Folder path"), text: $rootPath)
                    .textFieldStyle(.roundedBorder)
                Button(lang.t("选择...", "Choose...")) {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        rootPath = url.path
                        scan()
                    }
                }
                Button(isScanning ? lang.t("扫描中...", "Scanning...") : lang.t("开始扫描", "Scan")) {
                    scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isScanning)
            }

            if discovered.isEmpty {
                VStack(spacing: 6) {
                    Text(hasScanned ? lang.t("未发现新的 Git 仓库", "No Git repositories found") : lang.t("点击“开始扫描”查找本地项目", "Click \"Scan\" to search for local repositories"))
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
                                    StatusBadgePill(text: lang.t("已添加", "Added"), tint: .secondary)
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
                    Button(lang.t("全选未添加", "Select All New")) {
                        let existingSet = Set(store.repositories.map { URL(fileURLWithPath: $0.path).standardizedFileURL.path })
                        selectedPaths = Set(discovered.filter { !existingSet.contains(URL(fileURLWithPath: $0).standardizedFileURL.path) })
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(lang.t("取消", "Cancel")) { dismiss() }
                Button(lang.t("导入所选 (\(selectedPaths.count))", "Import Selected (\(selectedPaths.count))")) {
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
