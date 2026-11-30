import SwiftUI

@main
struct TrollsGramApp: App {
    @StateObject private var messengerViewModel = MessengerViewModel()

    var body: some Scene {
        WindowGroup {
            RootMessengerView()
                .environmentObject(messengerViewModel)
        }
    }
}
