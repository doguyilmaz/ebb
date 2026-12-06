import SwiftUI
@testable import EbbDesktop

// Standalone QA entry point. Never included in the shipping SwiftPM target.
@main
@MainActor
struct HomebrewInteractionApp: App {
    @StateObject private var fixture = HomebrewInteractionFixture()

    var body: some Scene {
        WindowGroup("ebb Homebrew interaction fixture") {
            VStack(spacing: 0) {
                HomebrewInteractionControls(fixture: fixture, state: fixture.state)
                EbbWorkspaceView(store: fixture.store)
            }.frame(minWidth: 1200, idealWidth: 1280, minHeight: 800, idealHeight: 840)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
    }
}
