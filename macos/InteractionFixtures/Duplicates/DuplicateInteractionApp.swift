import SwiftUI
@testable import EbbDesktop

@main
@MainActor
struct DuplicateInteractionApp: App {
    @StateObject private var fixture = DuplicateInteractionFixture()

    var body: some Scene {
        WindowGroup("ebb duplicate composition fixture") {
            VStack(spacing: 16) {
                HStack {
                    Text("TEST FIXTURE · No files are read or removed").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button("Activate window") { fixture.activate() }
                    Button(fixture.reference ? "Show all matches" : "Show reference match") { fixture.toggle() }
                    Button("Record layer composition") { fixture.record() }
                }
                Text(fixture.recordStatus).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).frame(height: 18)
                DuplicateComparisonWorkspace(result: fixture.result, matches: fixture.result.groups,
                                             choices: fixture.choices, reveal: { _ in })
            }.padding(20).background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
                .background(DuplicateInteractionAnchor(fixture: fixture))
                .frame(minWidth: 1000, idealWidth: 1240, minHeight: 740, idealHeight: 800)
                .preferredColorScheme(.dark)
        }.windowStyle(.hiddenTitleBar)
    }
}
