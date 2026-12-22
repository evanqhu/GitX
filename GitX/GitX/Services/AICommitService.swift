import Foundation

enum AICommitError: LocalizedError {
    case disabled
    case invalidEndpoint
    case emptyDiff
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .disabled: return L10n.t("尚未启用 AI 提交信息助手，请在设置中开启并配置接口。", "AI Commit Assistant is disabled. Enable and configure it in Settings.")
        case .invalidEndpoint: return L10n.t("AI 接口地址无效，请检查设置中的 Base URL。", "Invalid AI endpoint URL. Check Base URL in Settings.")
        case .emptyDiff: return L10n.t("当前没有已暂存（Staged）的改动可用于生成提交信息。", "No staged changes available to generate a commit message.")
        case let .apiError(msg): return msg
        }
    }
}

enum AICommitService {
    static func generateCommitMessage(diff: String, config: AIConfig) async throws -> String {
        guard config.isEnabled else { throw AICommitError.disabled }
        let trimmedDiff = diff.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDiff.isEmpty else { throw AICommitError.emptyDiff }

        return try await sendChatCompletion(
            config: config,
            systemPrompt: config.systemPrompt,
            userPrompt: "请根据以下 git diff 生成提交信息：\n\n\(trimmedDiff)"
        )
    }

    static func testConnection(config: AIConfig) async throws -> String {
        let reply = try await sendChatCompletion(
            config: config,
            systemPrompt: "你是连通性测试助手。",
            userPrompt: "请只回复 OK"
        )
        return reply
    }

    private static func sendChatCompletion(
        config: AIConfig,
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        var base = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.hasSuffix("/") { base.removeLast() }
        let endpointString = base.hasSuffix("/chat/completions") ? base : "\(base)/chat/completions"
        guard let url = URL(string: endpointString) else {
            throw AICommitError.invalidEndpoint
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": config.model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AICommitError.apiError(L10n.t("未收到有效的 HTTP 响应", "No valid HTTP response received"))
        }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw AICommitError.apiError(L10n.t("接口返回错误 \(http.statusCode)：\(text.prefix(200))", "API error \(http.statusCode): \(text.prefix(200))"))
        }

        return try parseContent(from: data)
    }

    /// 解析 /chat/completions 响应内容。
    /// 标准 OpenAI 格式直接取顶层 choices；部分代理网关会把完整响应包在
    /// `{ "body": {...}, "headers": {...}, "status_code": 200 }` 外壳里，这里做兼容解包。
    static func parseContent(from data: Data) throws -> String {
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AICommitError.apiError(L10n.t("无法解析模型返回内容", "Failed to parse model response"))
        }

        var json = raw
        if json["choices"] == nil, let body = json["body"] as? [String: Any] {
            if let statusCode = json["status_code"] as? Int, !(200...299).contains(statusCode) {
                let text = (try? JSONSerialization.data(withJSONObject: body))
                    .flatMap { String(data: $0, encoding: .utf8) } ?? ""
                throw AICommitError.apiError(L10n.t("接口返回错误 \(statusCode)：\(text.prefix(200))", "API error \(statusCode): \(text.prefix(200))"))
            }
            json = body
        }

        guard let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AICommitError.apiError(L10n.t("无法解析模型返回内容", "Failed to parse model response"))
        }

        return content
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
