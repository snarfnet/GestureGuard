import SwiftUI

@main
struct GestureGuardApp: App {
    var body: some Scene {
        WindowGroup {
            MonitorView()
                .preferredColorScheme(.dark)
        }
    }
}
