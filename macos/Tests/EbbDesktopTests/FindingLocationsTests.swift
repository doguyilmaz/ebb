import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

struct FindingLocationsTests {
    @Test func filenamesKeepCommandTextAndPOSIXPathBoundaries() {
        for (path, name) in [("/", "/"), ("/Studio/Cache/", "Cache"), ("/Studio/\u{0301}cache", "\u{0301}cache"),
                             ("/東京/作品.mov", "作品.mov"), ("tool --output ./cache", "tool --output ./cache")] {
            #expect(Target(path: path, bytes: 0, alloc: 0).cleanupFilename == name)
        }
    }

    @Test func nameSortUsesTheFilenameAcrossFoldersAndThePathToBreakTies() async throws {
        let paths = ["/A/zebra.data", "/B/frame10.data", "/Z/frame2.data", "/A/frame2.data", "tool --clean"]
        let targets = paths.map { Target(path: $0, bytes: 1, alloc: 1) }
        let index = FindingLocationsIndex()
        let sorted = try await index.prepare(.init(findingID: "previews", targets: targets, query: "", byName: true))
        #expect(sorted.map(\.path) == ["/A/frame2.data", "/Z/frame2.data", "/B/frame10.data", "tool --clean", "/A/zebra.data"])
        let inA = try await index.prepare(.init(findingID: "previews", targets: targets, query: "/A/", byName: true))
        #expect(inA.map(\.path) == ["/A/frame2.data", "/A/zebra.data"])
    }

    @Test func everyRecordedLocationSurvivesSortingAndSearchBeyondFifty() async throws {
        let index = FindingLocationsIndex()
        let targets = (0..<6000).reversed().map { Target(path: "/Users/sample/Preview-\($0)/thumbnail.data", bytes: UInt64($0), alloc: UInt64($0)) }
        let request = FindingLocationsRequest(findingID: "previews", targets: targets, query: "", byName: true)
        let start = ProcessInfo.processInfo.systemUptime
        let all = try await index.prepare(request)
        let firstSort = ProcessInfo.processInfo.systemUptime - start
        #expect(all.count == 6000)
        #expect(all.first?.path == "/Users/sample/Preview-0/thumbnail.data")
        #expect(all.last?.path == "/Users/sample/Preview-5999/thumbnail.data")
        let secondStart = ProcessInfo.processInfo.systemUptime
        let searched = try await index.prepare(.init(findingID: "previews", targets: targets, query: "Preview-5999/", byName: true))
        let secondTime = ProcessInfo.processInfo.systemUptime - secondStart
        #expect(searched.count == 1 && searched.first?.path == all.last?.path)
        let size = try await index.prepare(.init(findingID: "previews", targets: targets, query: "", byName: false))
        #expect(size.first?.bytes == 5999 && size.last?.bytes == 0)
        print("CLEANUP_LOCATION_INDEX count=\(all.count) initialNameMs=\(firstSort * 1000) cachedSearchMs=\(secondTime * 1000)")
    }

    @MainActor @Test func replacedQueryRejectsAnOlderUncancelledResponse() async {
        let gate = FindingLocationsReadGate()
        let state = FindingLocationsState(read: { try await gate.read($0) })
        let first = Task { await state.load(.init(findingID: "first", targets: [], query: "", byName: false)) }
        await gate.waitForReads(1)
        let second = Task { await state.load(.init(findingID: "second", targets: [], query: "", byName: false)) }
        await gate.waitForReads(2)
        let newer = Target(path: "/newer", bytes: 2, alloc: 2)
        await gate.deliver([newer], at: 1); await second.value
        await gate.deliver([Target(path: "/older", bytes: 1, alloc: 1)], at: 0); await first.value
        #expect(state.findingID == "second")
        #expect(state.phase.rows == [newer])
        #expect(state.phase.isReady)
    }

    @Test func protectedScopeUsesRecordedProtectionBeforeApplyingThePathQuery() async throws {
        let kept = Target(path: "/Studio/Harbor/Másters/Preview.cache", bytes: 10, alloc: 10, protection: "rule")
        let unknown = Target(path: "/Studio/Harbor/Legal/Preview.cache", bytes: 20, alloc: 20, protection: "future-reason")
        let match = Target(path: "/Studio/Harbor/Masters (local)/Preview.cache", bytes: 30, alloc: 30)
        let index = FindingLocationsIndex()
        let targets = [kept, match, unknown]
        let all = FindingLocationsRequest(findingID: "harbor", targets: targets, query: "", byName: false)
        let protected = FindingLocationsRequest(findingID: "harbor", targets: targets, query: "", byName: false, scope: .protected)
        let filtered = FindingLocationsRequest(findingID: "harbor", targets: targets, query: "MASTERS", byName: false, scope: .protected)
        let candidates = FindingLocationsRequest(findingID: "harbor", targets: targets, query: "MASTERS", byName: false, scope: .forReview)
        #expect(try await index.prepare(all) == [match, unknown, kept])
        #expect(try await index.prepare(protected) == [unknown, kept])
        #expect(try await index.prepare(filtered) == [kept])
        #expect(try await index.prepare(candidates) == [match])
    }

    @MainActor @Test func aNewScopeOrProtectionSnapshotRetiresRowsUntilItIsReady() async {
        let gate = FindingLocationsReadGate()
        let state = FindingLocationsState(read: { try await gate.read($0) })
        let kept = Target(path: "/Studio/Kept", bytes: 10, alloc: 10, protection: "cloud")
        let local = Target(path: "/Studio/Local", bytes: 20, alloc: 20)
        let targets = [kept, local]
        let all = FindingLocationsRequest(findingID: "studio", targets: targets, query: "", byName: false)
        let first = Task { await state.load(all) }
        await gate.waitForReads(1)
        await gate.deliver(targets, at: 0); await first.value

        let search = FindingLocationsRequest(findingID: "studio", targets: targets, query: "Kept", byName: false)
        #expect(state.display(for: search).rows == targets)
        #expect(!state.display(for: search).isReady)

        let protected = FindingLocationsRequest(findingID: "studio", targets: targets, query: "", byName: false, scope: .protected)
        #expect(state.display(for: protected).rows.isEmpty)
        let pending = Task { await state.load(protected) }
        await gate.waitForReads(2)
        #expect(state.phase.rows.isEmpty && !state.phase.isReady)
        await gate.deliver([kept], at: 1); await pending.value
        #expect(state.display(for: protected).rows == [kept])
        let changed = FindingLocationsRequest(findingID: "studio",
            targets: [.init(path: kept.path, bytes: 10, alloc: 10), local], query: "", byName: false, scope: .protected)
        #expect(state.display(for: changed).rows.isEmpty)
        #expect(!state.display(for: changed).isReady)
    }

    @MainActor @Test func cancelledPreparationDoesNotPublishAndReleasesItsOwner() async {
        let gate = FindingLocationsReadGate()
        var state: FindingLocationsState? = FindingLocationsState(read: { try await gate.read($0) })
        weak var released = state
        let task = Task { [state] in await state?.load(.init(findingID: "cancelled", targets: [], query: "", byName: false)) }
        await gate.waitForReads(1)
        task.cancel()
        await gate.deliver([Target(path: "/late", bytes: 1, alloc: 1)], at: 0)
        await task.value
        #expect(state?.phase.rows.isEmpty == true)
        #expect(state?.phase.isReady == false)
        state = nil
        #expect(released == nil)
    }
}
