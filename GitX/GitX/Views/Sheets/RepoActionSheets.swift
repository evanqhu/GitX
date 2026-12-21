import SwiftUI

struct NewGroupSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新建仓库分组")
                .font(.system(size: 16, weight: .bold))
            TextField("分组名称（如 工作项目、个人工具）", text: $name)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("创建") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        store.ensureGroup(named: trimmed)
                    }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}

struct CreateBranchSheet: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.dismiss) private var dismiss

    @State private var branchName = ""
    @State private var checkoutAfter = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新建分支")
                .font(.system(size: 16, weight: .bold))
            if let start = model.branchStartPoint {
                Text("基于提交：\(start.prefix(8))")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            } else {
                Text("基于当前分支：\(model.statusSummary.currentBranch)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            TextField("分支名称（如 feat/stats-panel）", text: $branchName)
                .textFieldStyle(.roundedBorder)
            Toggle("创建后立即切换到该分支", isOn: $checkoutAfter)
                .toggleStyle(.checkbox)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("创建分支") {
                    let name = branchName.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task {
                        await model.createBranch(name: name, startPoint: model.branchStartPoint, checkout: checkoutAfter)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(branchName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

struct SaveStashSheet: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.dismiss) private var dismiss

    @State private var message = ""
    @State private var includeUntracked = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("保存贮藏 (Stash)")
                .font(.system(size: 16, weight: .bold))
            TextField("贮藏说明（可选）", text: $message)
                .textFieldStyle(.roundedBorder)
            Toggle("同时包含未跟踪的文件 (-u)", isOn: $includeUntracked)
                .toggleStyle(.checkbox)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存贮藏") {
                    Task {
                        await model.saveStash(message: message, includeUntracked: includeUntracked)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

struct CreateTagSheet: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(\.dismiss) private var dismiss

    @State private var tagName = ""
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新建标签 (Tag)")
                .font(.system(size: 16, weight: .bold))
            if let target = model.tagTargetHash {
                Text("目标提交：\(target.prefix(8))")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            TextField("标签名称（如 v1.0.0）", text: $tagName)
                .textFieldStyle(.roundedBorder)
            TextField("附注信息（可选，留空为轻量标签）", text: $message)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("创建标签") {
                    let name = tagName.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task {
                        await model.createTag(name: name, target: model.tagTargetHash, message: message)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(tagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

struct RepoSettingsSheet: View {
    @Bindable var model: RepositoryWorkspaceModel
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var userName = ""
    @State private var userEmail = ""
    @State private var remoteURL = ""
    @State private var gitignoreText = ""
    @State private var selectedSection = 0

    private var gitignoreURL: URL {
        URL(fileURLWithPath: model.repository.path).appendingPathComponent(".gitignore")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                RepoAvatarBadge(name: model.repository.name, accentIndex: model.repository.accentIndex, size: 30, cornerRadius: 8)
                Text("\(model.repository.name) 仓库设置")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
            }

            Picker("", selection: $selectedSection) {
                Text("身份与远端").tag(0)
                Text(".gitignore").tag(1)
            }
            .pickerStyle(.segmented)

            if selectedSection == 0 {
                Form {
                    TextField("局部用户名 (user.name)", text: $userName, prompt: Text("留空则继承全局配置"))
                    TextField("局部邮箱 (user.email)", text: $userEmail, prompt: Text("留空则继承全局配置"))
                    if model.remotes.contains(where: { $0.name == "origin" }) {
                        TextField("Origin 远端地址", text: $remoteURL)
                    }
                }
                .formStyle(.grouped)
                .frame(height: 180)
            } else {
                TextEditor(text: $gitignoreText)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(height: 200)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
                    }
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存") {
                    Task { await save() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 500)
        .task {
            await model.loadBranchesAndMeta()
            userName = await GitService.readLocalConfig(at: model.repository.path, key: "user.name")
            userEmail = await GitService.readLocalConfig(at: model.repository.path, key: "user.email")
            remoteURL = model.remotes.first(where: { $0.name == "origin" })?.fetchURL ?? ""
            if let content = try? String(contentsOf: gitignoreURL, encoding: .utf8) {
                gitignoreText = content
            }
        }
    }

    private func save() async {
        do {
            if selectedSection == 0 {
                try await GitService.writeLocalConfig(at: model.repository.path, key: "user.name", value: userName)
                try await GitService.writeLocalConfig(at: model.repository.path, key: "user.email", value: userEmail)
                if !remoteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   model.remotes.contains(where: { $0.name == "origin" }) {
                    try await GitService.setRemoteURL(at: model.repository.path, name: "origin", url: remoteURL)
                }
                await model.loadBranchesAndMeta(force: true)
            } else {
                try gitignoreText.write(to: gitignoreURL, atomically: true, encoding: .utf8)
                await model.refreshStatusAndChanges()
            }
            store.showToast("已保存仓库设置")
            dismiss()
        } catch {
            store.showToast("保存失败：\(error.localizedDescription)", isError: true)
        }
    }
}
