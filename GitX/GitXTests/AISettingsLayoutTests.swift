import AppKit
import SwiftUI
import Testing
@testable import GitX

@MainActor
struct AISettingsLayoutTests {
    @Test func longNamesFitTheSettingsCardInBothLanguagesAndThemes() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AppStore(persistence: RepoStorePersistence(baseDirectory: directory))
        let model = String(repeating: "provider/model-long-name-", count: 6)
        store.settings.aiConfig.model = model
        store.settings.saveAIProfile(named: String(repeating: "Private account ", count: 8))
        for language in AppLanguage.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let rows = VStack(spacing: 10) {
                    AIProfileRow()
                    AIModelRow(selection: .constant(model), list: AIModelList(), refresh: {})
                }
                .environment(store)
                .environment(\.appLanguage, language)
                .environment(\.colorScheme, scheme)
                .frame(width: 548)
                .fixedSize(horizontal: false, vertical: true)
                let host = NSHostingView(rootView: rows)
                let size = host.fittingSize
                #expect(size.width == 548)
                #expect((70...82).contains(size.height))
            }
        }
    }
}
