import SwiftUI

struct ContentView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        MainView(session: store.primarySession)
            .environment(store.primarySession)
    }
}

#Preview {
    let previewStore = AppStore()
    return ContentView()
        .environment(previewStore)
}
