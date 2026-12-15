import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class WorkspaceNavigationTests: XCTestCase {
    func testEveryFeatureStaysReachableAndToolsReturnToThePreviousMainPage() {
        let state = WorkspaceNavigationState()
        XCTAssertEqual(Set(WorkspaceNavigationState.primary + WorkspaceNavigationState.tools + [.settings]), Set(SidebarSection.allCases))
        XCTAssertEqual(WorkspaceNavigationState.primary.count + WorkspaceNavigationState.tools.count + 1, SidebarSection.allCases.count)
        state.selectionChanged(.apps); state.showTools(from: .apps)
        XCTAssertTrue(state.showsTools); XCTAssertEqual(state.returnSection, .apps)
        for tool in WorkspaceNavigationState.tools { state.selectionChanged(tool); XCTAssertTrue(state.showsTools) }
        state.selectionChanged(.settings); XCTAssertTrue(state.showsTools)
        XCTAssertEqual(state.returnToMain(), .apps); XCTAssertFalse(state.showsTools)
        state.selectionChanged(.findings); XCTAssertFalse(state.showsTools)
        state.selectionChanged(.systemActivity); XCTAssertTrue(state.showsTools)
        XCTAssertEqual(state.returnToMain(), .findings)
    }

    func testExternalPageChangesKeepTheWorkspaceFieldEditor() async throws {
        let store = EbbStore()
        store.section = .findings
        let (host, window) = AppLibraryFixture.mount(FocusFixture(store: store), size: CGSize(width: 460, height: 704))
        defer { window.contentView = nil }
        let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        XCTAssertTrue(window.firstResponder === editor)
        let selection = NSRange(location: 3, length: 4)
        editor.setSelectedRange(selection)

        for (page, label, retired) in [(SidebarSection.maintenance, "Maintain", "More"), (.apps, "Apps", "Back")] {
            store.section = page
            for _ in 0..<4 { await Task.yield(); host.layoutSubtreeIfNeeded() }
            let labels = try RenderedViewText.frames(in: host, labels: [label, retired],
                                                    region: CGRect(x: 0, y: 0, width: 88, height: host.bounds.height))
            XCTAssertNotNil(labels[label], "The sidebar must have switched pages")
            XCTAssertNil(labels[retired], "Both sets of controls must never paint at once")
            XCTAssertTrue(window.firstResponder === editor)
            XCTAssertEqual(editor.selectedRange(), selection)
        }
    }

    private struct FocusFixture: View {
        @ObservedObject var store: EbbStore
        @State private var query = "sample folder"

        var body: some View {
            HStack {
                WorkspaceNavigation(selection: $store.section)
                VStack(alignment: .leading) {
                    Text("Persistent search")
                    EbbSearchField(prompt: "Find a folder", text: $query).frame(width: 220)
                }.frame(maxWidth: .infinity)
            }
        }
    }

    func testBothNavigationBanksKeepExactlyTheSameWidthWithoutPopupsOrScrollers() throws {
        for tools in [false, true] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let state = WorkspaceNavigationState()
                if tools { state.showTools(from: .apps) }
                let host = NSHostingView(rootView: WorkspaceNavigation(selection: .constant(tools ? .systemActivity : .apps), state: state).frame(width: 88, height: 704).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame.size = CGSize(width: 88, height: 704)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSPopUpButton || $0 is NSScrollView })
                let labels = tools ? ["Back", "Insights", "Homebrew", "History", "Removed", "Activity", "Maintain", "Helpers", "Settings"] : ["Storage", "Browse", "Clean up", "Apps", "Duplicates", "More", "Settings"]
                let otherBankControl = tools ? "More" : "Back"
                let words = try RenderedViewText.frames(in: host, labels: labels + [otherBankControl])
                for label in labels { XCTAssertNotNil(words[label], "Navigation label \(label) must fit") }
                XCTAssertNil(words[otherBankControl], "Only one navigation bank should be visible")
                if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("navigation-\(tools ? "tools" : "main")-\(name).png"))
                }
            }
        }
    }

    func testSelectionEdgeFitsBothNavigationBanks() {
        XCTAssertEqual(WorkspaceNavigationItemStyle.edgeHeight(for: 58), 24)
        XCTAssertEqual(WorkspaceNavigationItemStyle.edgeHeight(for: 52), 20)
    }
}
