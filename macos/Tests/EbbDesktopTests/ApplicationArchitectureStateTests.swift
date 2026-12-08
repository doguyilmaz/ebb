import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class ApplicationArchitectureStateTests: XCTestCase {
    func testLatePreviousAppAndCancelledResultsCannotReplaceCurrentReading() async throws {
        let first = ApplicationMetadata(name: "First", bundleId: "first", path: "/owned/First.app")
        let second = ApplicationMetadata(name: "Second", bundleId: "second", path: "/owned/Second.app")
        let pending = ArchitecturePendingRead()
        let state = ApplicationArchitectureState { app in try await pending.read(app) }
        let old = Task { await state.load(first) }
        await pending.waitForRead("first")
        let current = Task { await state.load(second) }
        await pending.waitForRead("second")
        let currentReport = ApplicationArchitectureReport(executableBytes: 100, architectures: [.init(cpuType: 0x0100_000c, cpuSubtype: 0, fileType: 2, offset: 0, size: 100)])
        await pending.finish("second", report: currentReport); await current.value
        XCTAssertEqual(state.phase, .ready(currentReport))
        await pending.finish("first", report: .init(executableBytes: 200, architectures: [])); await old.value
        XCTAssertEqual(state.phase, .ready(currentReport))
        let cancelled = Task { await state.load(first) }
        await pending.waitForRead("first"); cancelled.cancel()
        await pending.finish("first", report: currentReport); await cancelled.value
        XCTAssertEqual(state.phase, .idle)
    }
    func testReadIdentityChangesWithVersionExecutableRevisionAndPreviousContext() {
        func app(version: String = "1.0.0", executable: String = "Main", revision: String = "one") -> ApplicationMetadata {
            .init(name: "Owned", bundleId: "owned", version: version, path: "/owned/Owned.app", executable: executable, metadataRevision: revision)
        }
        let initial = ApplicationArchitectureReadKey(app())
        for key in [ApplicationArchitectureReadKey(app(version: "2.0.0")), ApplicationArchitectureReadKey(app(executable: "Updated")), ApplicationArchitectureReadKey(app(revision: "two")), ApplicationArchitectureReadKey(app(), previous: true)] { XCTAssertNotEqual(initial, key) }
    }
}
