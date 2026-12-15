import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseLocalFilterTests: XCTestCase {
    func testTypeFilterChangesTheRequestAndNeverReusesUnfilteredResults() {
        let original = LargeFilesQuery(path: "/scan", scanID: "saved", revision: 0, client: ObjectIdentifier(self),
                                       minimumBytes: 1 << 20, olderThanDays: 0)
        let state = ExploreState()
        state.largeFiles = .ready(original, [item("/scan/movie.mov", name: "movie.mov")])
        XCTAssertFalse(original.endpoint.contains("kind="))
        for kind in LargeFileKind.allCases where kind != .all {
            var filtered = original
            filtered.kind = kind
            XCTAssertTrue(filtered.endpoint.contains("kind=" + kind.rawValue))
            XCTAssertNil(state.visibleLargeFiles(for: filtered))
        }
    }

    func testLocalMatchesFollowTheSourceFilterAndReplacementEvidence() {
        let state = ExploreState()
        let client = ObjectIdentifier(self)
        let directory = DirectoryQuery(path: "/scan", scanID: "saved", revision: 0, client: client, source: .scanned)
        let files = LargeFilesQuery(path: "/scan", scanID: "saved", revision: 0, client: client, minimumBytes: 1 << 20, olderThanDays: 0)
        let original = item("/scan/Production/Résumé.pdf", name: "Résumé.pdf")
        let other = item("/scan/Production/東京.mov", name: "東京.mov")
        let largerCopy = item("/scan/Archive/RÉSUMÉ.pdf", name: "RÉSUMÉ.pdf", bytes: 2 << 20)
        state.directory = .loaded(directory, .scanned(.init(path: directory.path, items: [original, other])))
        state.largeFiles = .ready(files, [largerCopy])
        state.setFileFilter("résumé", at: directory.path)
        XCTAssertEqual(state.visibleDirectoryItems(for: directory), [original])
        XCTAssertEqual(state.visibleDirectoryItems(for: directory), [original])
        XCTAssertEqual(state.visibleLargeFiles(for: files), [largerCopy])
        XCTAssertEqual(state.visibleDirectoryItems(for: directory), [original])

        let protected = item(original.path, name: original.name, bytes: 1024, protected: true)
        state.directory = .loaded(directory, .scanned(.init(path: directory.path, items: [protected, other])))
        XCTAssertEqual(state.visibleDirectoryItems(for: directory), [protected])
        state.setFileFilter("東京", at: directory.path)
        XCTAssertEqual(state.visibleDirectoryItems(for: directory), [other])
        XCTAssertEqual(state.visibleLargeFiles(for: files), [])
        state.largeFiles = .ready(files, [other])
        XCTAssertEqual(state.visibleLargeFiles(for: files), [other])
        state.setFileFilter("", at: directory.path)
        XCTAssertEqual(state.visibleDirectoryItems(for: directory), [protected, other])

        state.invalidateDirectory()
        state.invalidateLargeFiles()
        XCTAssertNil(state.visibleDirectoryItems(for: directory))
        XCTAssertNil(state.visibleLargeFiles(for: files))
    }

    func testLiveListUsesTheEngineMatches() throws {
        let state = ExploreState()
        state.setFileFilter("location", at: "/scan")
        let query = DirectoryQuery(path: "/scan", scanID: "live", revision: 0, client: ObjectIdentifier(self),
                                   source: .live(filter: state.fileFilter(at: "/scan"), limit: 2000))
        let response = try JSONDecoder().decode(DirectoryResponse.self, from: Data("""
        {"path":"/scan","total":1,"matched":1,"truncated":false,"unreadable":0,"changed":0,
        "items":[{"path":"/scan/clip.mov","name":"clip.mov","kind":"file","alloc":4096,"bytes":4096,"files":1,"modified":1}]}
        """.utf8))
        state.directory = .loaded(query, .live(response))
        XCTAssertEqual(state.visibleDirectoryItems(for: query), response.items)
    }

    func testRepeatedRecordedMatchesKeepExactOrdering() {
        let state = ExploreState()
        let query = DirectoryQuery(path: "/scan", scanID: "saved", revision: 0,
                                   client: ObjectIdentifier(self), source: .scanned)
        let inventory = (0..<2000).map { index in
            let name = index.isMultiple(of: 7) ? "Harbor — Livraison finale \(index).mov" : "Harbor — Référence 東京 \(index).pdf"
            return item("/scan/\(name)", name: name)
        }
        let filter = "livraison"
        state.setFileFilter(filter, at: query.path)
        state.directory = .loaded(query, .scanned(.init(path: query.path, items: inventory)))
        let expected = inventory.filter { $0.name.localizedCaseInsensitiveContains(filter) }
        XCTAssertEqual(state.visibleDirectoryItems(for: query), expected)
        XCTAssertEqual(state.visibleDirectoryItems(for: query), expected)

        if ProcessInfo.processInfo.environment["EBB_BROWSE_FILTER_BENCHMARK"] == "1" {
            let repetitions = 80
            func elapsed(_ rows: () -> [FileItem]) -> Double {
                let start = ProcessInfo.processInfo.systemUptime
                var count = 0
                for _ in 0..<repetitions { count += rows().count }
                let microseconds = (ProcessInfo.processInfo.systemUptime - start) * 1_000_000 / Double(repetitions)
                XCTAssertEqual(count, expected.count * repetitions)
                return microseconds
            }

            var previous: [Double] = []
            var cached: [Double] = []
            let before = { inventory.filter { $0.name.localizedCaseInsensitiveContains(filter) } }
            let after = { state.visibleDirectoryItems(for: query) ?? [] }
            for sample in 0..<9 {
                if sample.isMultiple(of: 2) { previous.append(elapsed(before)); cached.append(elapsed(after)) }
                else { cached.append(elapsed(after)); previous.append(elapsed(before)) }
            }
            print("BROWSE_FILTER_US rows=\(inventory.count) matched=\(expected.count) previous=\(previous) retained=\(cached)")
        }
    }

    func testTypingInNameSortedRecordedAndLargeFileLists() async throws {
        let state = ExploreState()
        let directory = DirectoryQuery(path: "/scan", scanID: "saved", revision: 0, client: ObjectIdentifier(self), source: .scanned)
        let files = LargeFilesQuery(path: "/scan", scanID: "saved", revision: 0, client: ObjectIdentifier(self),
                                   minimumBytes: 1 << 20, olderThanDays: 0)
        let inventory = (0..<2000).map { index in
            let number = (index * 7919) % 2000
            let name = (number.isMultiple(of: 3) ? "Harbor" : "Horizon") + " Édition \(number).mov"
            return item("/scan/" + name, name: name, bytes: UInt64(number + 1) << 20, protected: number == 18)
        }
        state.directory = .loaded(directory, .scanned(.init(path: directory.path, items: inventory)))
        state.largeFiles = .ready(files, inventory)
        state.tableSortColumn = "name"
        state.tableSortAscending = true
        let oracle = FileTableRows(inventory, sort: state.fileTableSort)
        var elapsed: [Double] = []
        for recorded in [true, false] {
            await state.prepareFileTable(for: inventory) { true }
            for filter in ["h", "ha", "har", "édition 18", "aucun", ""] {
                let start = ProcessInfo.processInfo.systemUptime
                state.setFileFilter(filter, at: directory.path)
                let visible = try XCTUnwrap(recorded ? state.visibleDirectoryItems(for: directory) : state.visibleLargeFiles(for: files))
                let rows = state.tableRows(for: visible)
                elapsed.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
                let expected = oracle.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }
                XCTAssertEqual(Array(rows), expected)
                XCTAssertEqual(visible, inventory.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) })
                XCTAssertTrue(try XCTUnwrap(state.cachedFileRows).hasSource(inventory),
                              "Typing and clearing must keep the full name order available")
            }
        }
        print("BROWSE_NAME_FILTER_MS", elapsed)
    }

    func testFilteredOrderAcceptsAnEquivalentResponseAndRejectsChangedEvidenceOrFilenameBytes() throws {
        let original = item("/scan/Café.pdf", name: "Café.pdf")
        let other = item("/scan/Other.pdf", name: "Other.pdf")
        let rows = FileTableRows([other, original], sort: .init(column: "name", ascending: true))
        func project(_ incoming: FileItem) -> FileTableRows? {
            rows.restricted(to: .init(inventory: [other, incoming], filter: "caf"))
        }
        XCTAssertEqual(Array(try XCTUnwrap(project(original))), [original])
        XCTAssertNil(project(item(original.path, name: original.name, protected: true)))
        XCTAssertNil(project(item("/scan/Cafe\u{301}.pdf", name: "Cafe\u{301}.pdf")))
    }

    func testFilteredScrollPositionsFollowEachFolderAndAreDiscardedWithTheirQuery() {
        let state = ExploreState()
        let parent = "/scan", child = parent + "/Archive"
        let list = parent + "|List", large = child + "|Files"
        state.setFileFilter("proof", at: parent)
        state.setFileFilter("master", at: child)
        state.rememberTablePosition(92, for: list, path: parent, filter: "proof")
        state.rememberTablePosition(164, for: large, path: child, filter: "master")
        state.setFileFilter("reference", at: child)
        state.rememberTablePosition(40, for: large, path: child, filter: "master")
        XCTAssertEqual(state.tablePosition(for: list, path: parent, filter: "proof"), 92)
        XCTAssertEqual(state.tablePosition(for: large, path: child, filter: "reference"), 0)
        state.setFileFilter("master", at: child)
        XCTAssertEqual(state.tablePosition(for: large, path: child, filter: "master"), 0)
        for index in 0..<24 { state.setFileFilter("media", at: parent + "/Folder-\(index)") }
        XCTAssertEqual(state.fileFilter(at: parent), "")
        XCTAssertEqual(state.tablePosition(for: list, path: parent, filter: "proof"), 0)
        state.reset()
        XCTAssertEqual(state.fileFilter(at: parent + "/Folder-23"), "")
    }

    private func item(_ path: String, name: String, bytes: UInt64 = 4096, protected: Bool = false) -> FileItem {
        FileItem(path: path, name: name, kind: "file", alloc: bytes, bytes: bytes, files: 1, modified: 1, cloudProtected: protected)
    }
}
