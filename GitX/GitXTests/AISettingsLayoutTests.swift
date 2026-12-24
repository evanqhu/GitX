import AppKit
import SwiftUI
import Testing
@testable import GitX

@MainActor
struct AISettingsLayoutTests {
    @Test func longNamesFitTheSettingsCardInBothLanguagesAndThemes() {
        let model = String(repeating: "provider/model-long-name-", count: 6)
        for language in AppLanguage.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let rows = AIModelRow(selection: .constant(model), list: AIModelList(), refresh: {})
                .environment(\.appLanguage, language)
                .environment(\.colorScheme, scheme)
                .frame(width: 548)
                .fixedSize(horizontal: false, vertical: true)
                let host = NSHostingView(rootView: rows)
                let size = host.fittingSize
                #expect(size.width == 548)
                #expect((30...36).contains(size.height))
            }
        }
    }
}
