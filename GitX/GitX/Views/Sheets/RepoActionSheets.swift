import SwiftUI

struct NewGroupSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var lang
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lang.t("新建仓库分组", "New Repository Group"))
                .font(.system(size: 16, weight: .bold))
            TextField(lang.t("分组名称（如 工作项目、个人工具）", "Group name (e.g. Work, Personal)"), text: $name)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button(lang.t("取消", "Cancel")) { dismiss() }
                Button(lang.t("创建", "Create")) {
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
    @Environment(\.appLanguage) private var lang

    @State private var branchName = ""
    @State private var checkoutAfter = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lang.t("新建分支", "New Branch"))
                .font(.system(size: 16, weight: .bold))
            if let start = model.branchStartPoint {
                Text(lang.t("基于提交：\(start.prefix(8))", "From commit: \(start.prefix(8))"))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            } else {
                Text(lang.t("基于当前分支：\(model.statusSummary.currentBranch)", "From current branch: \(model.statusSummary.currentBranch)"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            TextField(lang.t("分支名称（如 feat/stats-panel）", "Branch name (e.g. feat/stats-panel)"), text: $branchName)
                .textFieldStyle(.roundedBorder)
            Toggle(lang.t("创建后立即切换到该分支", "Checkout branch after creating"), isOn: $checkoutAfter)
                .toggleStyle(.checkbox)

            HStack {
                Spacer()
                Button(lang.t("取消", "Cancel")) { dismiss() }
                Button(lang.t("创建分支", "Create Branch")) {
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
    @Environment(\.appLanguage) private var lang

    @State private var message = ""
    @State private var includeUntracked = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lang.t("保存贮藏 (Stash)", "Save Stash"))
                .font(.system(size: 16, weight: .bold))
            TextField(lang.t("贮藏说明（可选）", "Stash message (optional)"), text: $message)
                .textFieldStyle(.roundedBorder)
            Toggle(lang.t("同时包含未跟踪的文件 (-u)", "Include untracked files (-u)"), isOn: $includeUntracked)
                .toggleStyle(.checkbox)

            HStack {
                Spacer()
                Button(lang.t("取消", "Cancel")) { dismiss() }
                Button(lang.t("保存贮藏", "Save Stash")) {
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
    @Environment(\.appLanguage) private var lang

    @State private var tagName = ""
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lang.t("新建标签 (Tag)", "New Tag"))
                .font(.system(size: 16, weight: .bold))
            if let target = model.tagTargetHash {
                Text(lang.t("目标提交：\(target.prefix(8))", "Target commit: \(target.prefix(8))"))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            TextField(lang.t("标签名称（如 v1.0.0）", "Tag name (e.g. v1.0.0)"), text: $tagName)
                .textFieldStyle(.roundedBorder)
            TextField(lang.t("附注信息（可选，留空为轻量标签）", "Annotation message (optional)"), text: $message)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button(lang.t("取消", "Cancel")) { dismiss() }
                Button(lang.t("创建标签", "Create Tag")) {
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
    @Environment(\.appLanguage) private var lang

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
            let liveRepo = store.repositories.first(where: { $0.id == model.repository.id }) ?? model.repository
            HStack(spacing: 12) {
                RepoAvatarBadge(
                    name: liveRepo.name,
                    accentIndex: liveRepo.accentIndex,
                    size: 36,
                    cornerRadius: 9,
                    imagePath: store.iconPath(for: liveRepo)
                )
                Text(lang.t("\(liveRepo.name) 仓库设置", "\(liveRepo.name) Settings"))
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button(lang.t("选择图标", "Choose Icon")) {
                    store.chooseRepositoryIconPanel(for: liveRepo.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                if liveRepo.iconFileName != nil {
                    Button(lang.t("恢复默认", "Reset")) {
                        store.resetRepositoryIcon(for: liveRepo.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Picker("", selection: $selectedSection) {
                Text(lang.t("身份与远端", "Identity & Remote")).tag(0)
                Text(".gitignore").tag(1)
            }
            .pickerStyle(.segmented)

            if selectedSection == 0 {
                Form {
                    TextField(lang.t("局部用户名 (user.name)", "Local user.name"), text: $userName, prompt: Text(lang.t("留空则继承全局配置", "Leave empty to inherit global")))
                    TextField(lang.t("局部邮箱 (user.email)", "Local user.email"), text: $userEmail, prompt: Text(lang.t("留空则继承全局配置", "Leave empty to inherit global")))
                    if model.remotes.contains(where: { $0.name == "origin" }) {
                        TextField(lang.t("Origin 远端地址", "Origin Remote URL"), text: $remoteURL)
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
                Button(lang.t("取消", "Cancel")) { dismiss() }
                Button(lang.t("保存", "Save")) {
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
            store.showToast(lang.t("已保存仓库设置", "Saved repository settings"))
            dismiss()
        } catch {
            store.showToast(lang.t("保存失败：\(error.localizedDescription)", "Save failed: \(error.localizedDescription)"), isError: true)
        }
    }
}
