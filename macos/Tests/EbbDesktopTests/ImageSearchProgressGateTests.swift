import EbbRuntime
import XCTest
@testable import EbbDesktop

final class ImageSearchProgressGateTests: XCTestCase {
    func testHighFrequencyWorkProducesBoundedUpdatesButKeepsPhaseAndCompletion() {
        var gate = ImageSearchProgressGate()
        let start: UInt64 = 1_000_000
        XCTAssertTrue(gate.accepts(.loading(completed: 0, total: 1000), now: start))
        // A phase change is immediate even though less than 100 ms elapsed.
        XCTAssertTrue(gate.accepts(.comparing(completed: 0, total: 1000), now: start))
        var updates = 0
        for index in 1...1000 {
            if gate.accepts(.comparing(completed: index, total: 1000), now: start + UInt64(index) * 1_000_000) { updates += 1 }
        }
        XCTAssertEqual(updates, 10, "A thousand work callbacks must not become a thousand window updates")
        XCTAssertTrue(gate.accepts(.validating(completed: 0, total: 1000), now: start + 1_001_000_000))
        XCTAssertTrue(gate.accepts(.validating(completed: 1000, total: 1000), now: start + 1_002_000_000))
        XCTAssertFalse(gate.accepts(.validating(completed: 1000, total: 1000), now: start + 1_003_000_000))
    }
}
