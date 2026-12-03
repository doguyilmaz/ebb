import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapHoverStateTests: XCTestCase {
    func testFolderContextDefersBothMapLayoutsUntilInteractionIsNeeded() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        var context = DiskMapHoverContext(root: root, base: slice.path)
        XCTAssertNil(context.nodes)
        context.prepareForInteraction()
        let work = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        let key = DiskMapHoverItem(node: work, path: slice.path + "/Work")
        XCTAssertEqual(context.nodes?[key], work)
        var expected = Set([false, true].flatMap { SunburstLayout.parts(root: root, base: slice.path, unique: $0).map(\.hoverItem) })
        let empty = try XCTUnwrap(root.children?.first { $0.name == "Empty" })
        expected.insert(.init(node: empty, path: slice.path + "/Empty"))
        XCTAssertEqual(Set(try XCTUnwrap(context.nodes).keys), expected)
    }

    func testEquivalentFolderSpellingsRetireHoverAndRejectThePreviousReceiver() throws {
        let root = try XCTUnwrap(DiskMapHoverTestFixture.slice().root), state = DiskMapHoverState()
        let first = "/caf\u{e9}", other = "/cafe\u{301}"
        state.configure(root: root, base: first)
        let previous = try XCTUnwrap(state.contextID(root: root, base: first))
        let receiver = DiskMapHoverTestReceiver(), owner = UUID()
        let lease = try XCTUnwrap(state.register(owner: owner, context: previous, source: .chart, receiver: receiver))
        let work = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        state.focus(.init(node: work, path: first + "/Work"), from: lease)
        XCTAssertNotNil(receiver.last)
        state.configure(root: root, base: other)
        XCTAssertNil(receiver.last)
        XCTAssertNil(state.contextID(root: root, base: first))
        XCTAssertNil(state.register(owner: owner, context: previous, source: .chart, receiver: receiver))
        let next = try XCTUnwrap(state.contextID(root: root, base: other))
        let nextLease = try XCTUnwrap(state.register(owner: owner, context: next, source: .chart, receiver: receiver))
        state.focus(.init(node: work, path: other + "/Work"), from: nextLease)
        XCTAssertEqual(receiver.last?.item.path.utf8.map { $0 }, Array((other + "/Work").utf8))
    }

    func testRepeatedHoverDoesNotRepublishAndLateExitCannotClearANewerSource() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root), state = DiskMapHoverState()
        state.configure(slice)
        let context = try XCTUnwrap(state.contextID(root: root, base: slice.path))
        let chart = DiskMapHoverTestReceiver(), row = DiskMapHoverTestReceiver()
        let chartLease = try XCTUnwrap(state.register(owner: UUID(), context: context, source: .chart, receiver: chart))
        let rowLease = try XCTUnwrap(state.register(owner: UUID(), context: context, source: .row, receiver: row))
        let work = try XCTUnwrap(SunburstLayout.parts(root: root, base: slice.path, unique: false).first { $0.node.name == "Work" })
        for _ in 0..<1000 { state.focus(work.hoverItem, from: rowLease) }
        XCTAssertEqual(state.publications, 1); XCTAssertEqual(chart.last?.item, work.hoverItem)
        state.focus(work.hoverItem, from: chartLease); state.clear(from: rowLease)
        XCTAssertEqual(state.current?.lease, chartLease)
        state.clear(from: chartLease); XCTAssertNil(row.last); XCTAssertNil(state.current)
    }
    func testSamePathReplacementRetiresOldLeasesAndDoesNotRetargetTheNewFileIdentity() throws {
        let old = try DiskMapHoverTestFixture.slice(), fresh = try DiskMapHoverTestFixture.slice(workID: 42)
        let oldRoot = try XCTUnwrap(old.root), newRoot = try XCTUnwrap(fresh.root), state = DiskMapHoverState(), receiver = DiskMapHoverTestReceiver(), owner = UUID()
        state.configure(old)
        let oldContext = try XCTUnwrap(state.contextID(root: oldRoot, base: old.path))
        let lease = try XCTUnwrap(state.register(owner: owner, context: oldContext, source: .chart, receiver: receiver))
        let work = try XCTUnwrap(oldRoot.children?.first { $0.name == "Work" })
        state.focus(.init(node: work, path: "/SampleDisk/Work"), from: lease)
        state.configure(fresh); XCTAssertNil(receiver.last)
        let newContext = try XCTUnwrap(state.contextID(root: newRoot, base: fresh.path)); XCTAssertNotEqual(newContext, oldContext)
        let replacement = try XCTUnwrap(state.register(owner: owner, context: newContext, source: .chart, receiver: receiver))
        state.focus(.init(node: work, path: "/SampleDisk/Work"), from: lease); XCTAssertNil(state.current)
        let newWork = try XCTUnwrap(newRoot.children?.first { $0.name == "Work" })
        state.focus(.init(node: newWork, path: "/SampleDisk/Work"), from: replacement)
        state.unregister(lease); XCTAssertEqual(state.current?.node.id, 42)
        XCTAssertNil(state.register(owner: UUID(), context: oldContext, source: .row, receiver: receiver))
    }
    func testWeakReceiversDrainAndReentrantRetirementDoesNotReplayOldFocus() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root), state = DiskMapHoverState()
        state.configure(slice)
        let context = try XCTUnwrap(state.contextID(root: root, base: slice.path))
        let work = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        weak var released: DiskMapHoverTestReceiver?
        do {
            let receiver = DiskMapHoverTestReceiver(); released = receiver
            let lease = try XCTUnwrap(state.register(owner: UUID(), context: context, source: .chart, receiver: receiver))
            state.focus(.init(node: work, path: "/SampleDisk/Work"), from: lease)
        }
        XCTAssertNil(released); XCTAssertNil(state.current); XCTAssertEqual(state.retainedReceiverCount(), 0)
        let first = DiskMapHoverTestReceiver(), second = DiskMapHoverTestReceiver()
        let lease = try XCTUnwrap(state.register(owner: UUID(), context: context, source: .chart, receiver: first))
        _ = state.register(owner: UUID(), context: context, source: .row, receiver: second)
        first.onReceive = { focus in if focus != nil { state.configure(nil) } }
        state.focus(.init(node: work, path: "/SampleDisk/Work"), from: lease)
        XCTAssertNil(first.last); XCTAssertNil(second.last); XCTAssertNil(state.current)
        XCTAssertEqual(state.retainedReceiverCount(), 0)
        first.onReceive = nil
    }
}
