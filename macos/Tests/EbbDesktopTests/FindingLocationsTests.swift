import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

struct FindingLocationsTests {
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
