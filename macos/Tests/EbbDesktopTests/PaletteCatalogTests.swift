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

    func testQuickActionSearchPrioritizesTheChosenGroupAndExposesSpecializedTasks() {
        let store = EbbStore()
        for group in QuickActionGroup.allCases {
            let entries = PaletteCatalog.commands(in: store, disks: nil, query: "", taskGroup: group)
            let groupIDs = group.actions.map { "action:" + $0.rawValue } + group.relatedCommands.map(\.id)
            XCTAssertEqual(Array(entries.filter { $0.group == .tasks }.prefix(groupIDs.count).map(\.id)), groupIDs)
            XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
            for id in ["similar-images", "similar-pdfs", "app-left-behind", "homebrew-updates"] {
                XCTAssertTrue(entries.contains { $0.id == id })
            }
            let matches = PaletteCatalog.commands(in: store, disks: nil, query: "exact copies", taskGroup: group)
            XCTAssertEqual(matches.first?.id, "action:duplicates")
        }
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
            ("How do I remove an app?", "action:apps"),
            ("I want to find exact copies", "action:duplicates"),
            ("Where is the Trash?", "page:Removed files"),
            ("How do I get my files back?", "page:Removed files"),
            ("Please compare my photos", "similar-images"),
            ("Can I compare PDFs?", "similar-pdfs"),
            ("How can I compare PDF pages?", "similar-pdfs"),
            ("where can i find files left behind by apps?", "app-left-behind"),
            ("update my Homebrew packages", "homebrew-updates"),
        ] {
            XCTAssertEqual(PaletteCatalog.commands(in: store, disks: nil, query: query).first?.id, expected, query)
        }
    }

    func testUnrelatedOrUnimplementedTasksAndLiteralFileNamesAreNotInvented() {
        for query in ["dns", "fan control", "boost speed", "uninstall banana", "/scan/cleanup.log", "cleanup.log", "stall",
                      "How do I uninstall a banana?", "Where is the /scan/cleanup.log?", "How can I clean up .cache?"] {
            XCTAssertTrue(PaletteCatalog.commands(in: EbbStore(), disks: nil, query: query).isEmpty, query)
        }
    }

    func testSearchResultsOpenTheSpecificWorkflowAfterDismissal() throws {
        let store = EbbStore()
        for (query, mode) in [("similar images", DuplicateMode.images), ("compare PDF pages", .pdfs)] {
            let command = try XCTUnwrap(PaletteCatalog.commands(in: store, disks: nil, query: query).first)
            store.showCommands = true
            store.choosePaletteCommand(command.destination)
            XCTAssertTrue(store.finishPaletteDismissal())
            XCTAssertEqual(store.section, .duplicates)
            XCTAssertEqual(store.duplicateMode, mode)
        }
        let leftBehind = try XCTUnwrap(PaletteCatalog.commands(in: store, disks: nil, query: "left behind").first)
        leftBehind.destination.perform(in: store)
        XCTAssertEqual(store.section, .apps)
        XCTAssertEqual(store.appsState.page, .leftovers)
        store.brewState.filter = .all
        store.brewState.query = "an old package"
        let updates = try XCTUnwrap(PaletteCatalog.commands(in: store, disks: nil, query: "Homebrew updates").first)
        updates.destination.perform(in: store)
        XCTAssertEqual(store.section, .homebrew)
        XCTAssertEqual(store.brewState.filter, .updates)
        XCTAssertEqual(store.brewState.updateScope, .all)
        XCTAssertTrue(store.brewState.query.isEmpty)
        XCTAssertFalse(store.brewState.isRunning)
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
