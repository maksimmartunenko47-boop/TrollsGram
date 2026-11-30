import SwiftUI

@main
struct TrollsGramApp: App {
    @StateObject private var viewModel = MessengerViewModel()

    var body: some Scene {
        WindowGroup {
            TrollsGramRootView()
                .environmentObject(viewModel)
        }
    }
}
