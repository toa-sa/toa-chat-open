import SwiftUI

@main
struct TOAChatApp: App {
    init() { ToaFonts.register() }
    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(Persistence.shared)
    }
}
