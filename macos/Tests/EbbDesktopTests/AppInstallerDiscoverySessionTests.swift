import EbbCore
import EbbRuntime
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInstallerDiscoverySessionTests: XCTestCase {
    func testReopeningUsesTheLastCheckAndFailedRefreshKeepsIt() async {
        let session = AppInstallerDiscoverySession()
        let first = Self.report(at: 100)
        await session.read(force: false) { _ in first }
        let probe = DiscoveryReads()
        await session.read(force: false) { _ in
            await probe.increment()
            return Self.report(at: 200)
        }
        let unexpectedReads = await probe.count
        XCTAssertEqual(unexpectedReads, 0)
        XCTAssertEqual(session.report?.checkedAt, first.checkedAt)
        await session.read(force: true) { _ in throw URLError(.cannotLoadFromNetwork) }
        XCTAssertEqual(session.activity, .failed)
        XCTAssertEqual(session.report?.checkedAt, first.checkedAt)
        await session.read(force: true) { _ in Self.report(at: 300) }
        XCTAssertEqual(session.activity, .idle)
        XCTAssertEqual(session.report?.checkedAt, Date(timeIntervalSince1970: 300))
    }

    func testResetDuringAReadRefusesLateProgressAndResults() async {
        let session = AppInstallerDiscoverySession()
        let (started, signal) = AsyncStream<Void>.makeStream()
        let (results, next) = AsyncStream<ApplicationInstallerDiscoveryResult>.makeStream()
        let task = Task {
            await session.read(force: false) { progress in
                signal.yield(())
                var queue = results.makeAsyncIterator()
                let report = await queue.next() ?? Self.report(at: 100)
                await progress(1, 2)
                return report
            }
        }
        var pending = started.makeAsyncIterator()
        _ = await pending.next()
        session.reset()
        let current = Self.report(at: 200)
        await session.read(force: false) { _ in current }
        next.yield(Self.report(at: 100))
        next.finish()
        signal.finish()
        await task.value
        XCTAssertEqual(session.report?.checkedAt, current.checkedAt)
        XCTAssertEqual(session.activity, .idle)
    }

    nonisolated private static func report(at time: TimeInterval) -> ApplicationInstallerDiscoveryResult {
        .init(apps: [], checkedReceipts: 1, totalReceipts: 1, uncheckedPaths: 0,
              checkedAt: Date(timeIntervalSince1970: time), isComplete: true)
    }
}

private actor DiscoveryReads {
    private(set) var count = 0
    func increment() { count += 1 }
}
