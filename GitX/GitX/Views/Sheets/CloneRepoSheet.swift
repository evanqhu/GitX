import AppKit
import SwiftUI

struct CloneRepoSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = ""
    @State private var destinationParent = (NSHomeDirectory() as NSString).appendingPathComponent("Code")
    @State private var folderName = ""
    @State private var isCloning = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                RepoAvatarBadge(name: "C", accentIndex: 1, size: 32, cornerRadius: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text("从 URL 克隆仓库")
                        .font(.system(size: 16, weight: .bold))
                    Text("支持 HTTPS 或 SSH 地址，克隆完成后自动加入列表")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Form {
                TextField("仓库地址 (URL)", text: $urlText, prompt: Text("https://github.com/user/repo.git"))
                HStack {
                    TextField("目标父目录", text: $destinationParent)
                    Button("选择...") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.canCreateDirectories = true
                        if panel.runModal() == .OK, let url = panel.url {
                            destinationParent = url.path
                        }
                    }
                }
                TextField("文件夹名（可选）", text: $folderName, prompt: Text("默认自动从 URL 提取"))
            }
            .formStyle(.grouped)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color(hex: 0xEF4444))
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isCloning ? "正在克隆..." : "开始克隆") {
                    Task { await startClone() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCloning)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func startClone() async {
        isCloning = true
        errorMessage = nil
        defer { isCloning = false }
        do {
            let clonedPath = try await GitService.cloneRepository(
                url: urlText,
                destinationParent: destinationParent,
                folderName: folderName.isEmpty ? nil : folderName
            )
            await store.addRepository(path: clonedPath, selectAfter: true)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
