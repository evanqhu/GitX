import Foundation
import Testing
@testable import GitX

struct AIProfileTests {
    private let account = AIConfig(isEnabled: true, preset: .custom, baseURL: "https://example.test/v1",
                                   apiKey: "first-key", model: "alpha", systemPrompt: "Shared prompt")

    @Test func switchingHostsOrDowngradingTransportClearsOldAccount() {
        var config = account
        config.editBaseURL("https://example.test/other")
        #expect(config.apiKey == account.apiKey)
        #expect(config.model.isEmpty)
        for url in ["https://other.test/v1", "http://example.test/v1", "https://example.test:8443/v1", ""] {
            config = account
            config.editBaseURL(url)
            #expect(config.apiKey.isEmpty)
            #expect(config.model.isEmpty)
        }
    }
}

@MainActor
struct AIModelRefreshTests {
    private let account = AIConfig(isEnabled: true, preset: .custom, baseURL: "https://example.test/v1",
                                   apiKey: "first-key", model: "alpha")

    @Test func onlyReadyAccountsRefreshAutomatically() async {
        let list = AIModelList()
        var config = account
        config.isEnabled = false
        #expect(!AIModelRequest(config).canAutoLoad)
        config.isEnabled = true
        config.apiKey = ""
        #expect(!AIModelRequest(config).canAutoLoad)
        #expect(AIModelRequest(AIConfig(isEnabled: true)).canAutoLoad)
        #expect(AIModelRequest(account).canAutoLoad)
        await list.load(AIModelRequest(config), delay: .zero) { _ in
            Issue.record("Incomplete accounts should not auto-refresh")
            return []
        }
        await list.load(AIModelRequest(config, refresh: 1)) { _ in ["local"] }
        #expect(list.models == ["local"])
    }

    @Test func cancellingDuringDebounceSkipsTheNetwork() async {
        let list = AIModelList()
        let task = Task {
            await list.load(AIModelRequest(account), delay: .seconds(10)) { _ in
                Issue.record("Superseded input must not start a request")
                return []
            }
        }
        await Task.yield()
        task.cancel()
        await task.value
        #expect(!list.loading)
        #expect(list.error == nil)
    }

    @Test func lateResponseCannotReplaceNewAccountModels() async {
        let list = AIModelList()
        var next = account
        next.apiKey = "second-key"
        let latest = AIModelRequest(next)
        await list.load(AIModelRequest(account), delay: .zero) { _ in
            await list.load(latest, delay: .zero) { config in
                #expect(config.apiKey == "second-key")
                return ["beta"]
            }
            return ["stale"]
        }
        #expect(list.models == ["beta"])
        #expect(!list.loading)
        #expect(list.error == nil)
    }
}
