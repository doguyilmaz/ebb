import SwiftUI
@testable import EbbDesktop

struct HomebrewInteractionControls: View {
    @ObservedObject var fixture: HomebrewInteractionFixture
    @ObservedObject var state: BrewState

    var body: some View {
        HStack(spacing: 14) {
            Text("TEST FIXTURE · No Homebrew commands run").font(.system(size: 12, weight: .semibold))
            Picker("Outcome", selection: $fixture.outcome) {
                Text("Success").tag("success")
                Text("Version stays the same").tag("unchanged")
                Text("Command fails").tag("command-failure")
                Text("Inventory check fails").tag("follow-up-failure")
            }.pickerStyle(.segmented).frame(width: 440).disabled(state.isRunning)
            Text(fixture.phaseLabel).font(.system(size: 12))
            Spacer(minLength: 0)
            Button("Next phase") { fixture.advance() }.disabled(!fixture.waiting)
        }.padding(12).background(Color.orange.opacity(0.12))
    }
}
