import XCTest
@testable import EbbDesktop

@MainActor
final class PaletteCatalogTests: XCTestCase {
    func testScopesPartitionTheCatalogWithoutDroppingAnyDestination() {
        let entries = PaletteCatalog.commands(in: EbbStore(), disks: nil, query: "")
        let filtered = [PaletteScope.tasks, .files, .places].flatMap { scope in entries.filter { scope.includes($0.group) } }
        XCTAssertEqual(Set(filtered.map(\.id)), Set(entries.map(\.id)))
        XCTAssertEqual(filtered.count, entries.count)
        XCTAssertTrue(PaletteGroup.allCases.allSatisfy { PaletteScope.all.includes($0) })
        XCTAssertTrue(PaletteScope.files.includes(.files))
        XCTAssertTrue(PaletteScope.places.includes(.disks))
        XCTAssertFalse(PaletteScope.tasks.includes(.files))
    }

    func testEveryExistingPageAndQuickTaskRemainsAvailable() {
        let entries = PaletteCatalog.commands(in: EbbStore(), disks: nil, query: "")
        for page in SidebarSection.allCases { XCTAssertTrue(entries.contains { $0.id == "page:" + page.rawValue }) }
        for task in WorkspaceQuickAction.allCases { XCTAssertTrue(entries.contains { $0.id == "action:" + task.rawValue }) }
        for id in ["changes", "full", "choose", "help"] { XCTAssertTrue(entries.contains { $0.id == id }) }
    }

    func testEverydayTaskWordsReachTheIntendedAction() {
        let store = EbbStore()
        for (query, expected) in [
            ("uninstall", "action:apps"), ("remove app", "action:apps"), ("app remove", "action:apps"),
            ("  REMOVE   APP  ", "action:apps"), ("login items", "action:background"),
            ("start up", "action:background"), ("thumbnail", "action:maintenance"),
            ("quick look", "action:maintenance"), ("permissions", "help"),
            ("déveloper", "action:developer"), ("restore", "page:Removed files"),
            ("see what's busy", "action:systemActivity"),
        ] {
            XCTAssertEqual(PaletteCatalog.commands(in: store, disks: nil, query: query).first?.id, expected, query)
        }
    }

    func testUnrelatedOrUnimplementedTasksAndLiteralFileNamesAreNotInvented() {
        for query in ["dns", "fan control", "boost speed", "uninstall banana", "/scan/cleanup.log", "cleanup.log", "stall"] {
            XCTAssertTrue(PaletteCatalog.commands(in: EbbStore(), disks: nil, query: query).isEmpty, query)
        }
    }

    func testExactAndTitleMatchesRankBeforeBroaderKeywords() {
        let exact = PaletteCommand(id: "exact", title: "Preview", symbol: "doc", destination: .help)
        let alias = PaletteCommand(id: "alias", title: "Maintenance", symbol: "doc", keywords: ["preview"], destination: .help)
        XCTAssertGreaterThan(exact.matchScore("preview")!, alias.matchScore("preview")!)
        XCTAssertNil(alias.matchScore("preview missing"))
    }

    func testAnExactPageMatchLeadsTheVisibleAndKeyboardResultOrder() {
        let commands = PaletteCatalog.commands(in: EbbStore(), disks: nil, query: "apps")
        let state = PaletteSearchState()
        XCTAssertEqual(commands.first?.id, "page:Apps")
        XCTAssertTrue(commands.contains { $0.id == "app-updates" })
        let visibleIDs = PaletteResultRow.rows(commands).compactMap { row -> String? in
            if case .command(let command) = row { return command.id }
            return nil
        }
        XCTAssertEqual(visibleIDs, commands.map(\.id))
        XCTAssertEqual(state.selection(in: commands), "page:Apps")
        state.move(1, in: commands)
        XCTAssertEqual(state.selection(in: commands), visibleIDs.dropFirst().first)
    }

    func testSelectionMovesAcrossCommandsRatherThanGroupHeadersAndKeepsItsIdentity() {
        let state = PaletteSearchState()
        let commands = PaletteCatalog.commands(in: EbbStore(), disks: nil, query: "")
        state.move(1, in: commands)
        XCTAssertEqual(state.selection(in: commands), commands[1].id)
        XCTAssertEqual(state.selection(in: [commands[0], commands[2], commands[1]]), commands[1].id)
        state.move(1000, in: commands)
        XCTAssertEqual(state.selection(in: commands), commands.last?.id)
        state.move(-1000, in: commands)
        XCTAssertEqual(state.selection(in: commands), commands.first?.id)
        state.query = "new query"
        XCTAssertNil(state.selectedID)
        XCTAssertNil(state.selection(in: []))
    }

    func testChosenTaskWaitsForDismissalAndRunsOnlyOnce() {
        let store = EbbStore()
        store.showCommands = true
        store.choosePaletteCommand(.task(.apps))
        XCTAssertEqual(store.section, .overview)
        XCTAssertFalse(store.showCommands)
        XCTAssertTrue(store.finishPaletteDismissal())
        XCTAssertEqual(store.section, .apps)
        XCTAssertFalse(store.finishPaletteDismissal())
    }

    func testClosingTheAppDropsAQueuedCommand() async {
        let store = EbbStore()
        store.showCommands = true
        store.choosePaletteCommand(.task(.apps))
        await store.stop()
        XCTAssertFalse(store.finishPaletteDismissal())
        XCTAssertEqual(store.section, .overview)
    }
}
