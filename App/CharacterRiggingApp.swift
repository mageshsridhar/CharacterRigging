import SwiftUI

@main
struct CharacterRiggingApp: App {
    init() {
        #if DEBUG
        TouchIndicators.installIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
