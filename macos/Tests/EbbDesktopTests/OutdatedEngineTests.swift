import XCTest
@testable import EbbDesktop

final class OutdatedEngineTests: XCTestCase {
    func testOnlyAnEngineOlderThanTheAppIsReported() {
        XCTAssertEqual(OutdatedEngine.version(engine: "0.1.6", app: "0.8.700"), "0.1.6")
        XCTAssertEqual(OutdatedEngine.version(engine: "0.8.99", app: "0.8.700"), "0.8.99")
        XCTAssertNil(OutdatedEngine.version(engine: "0.8.700", app: "0.8.700"))
        XCTAssertNil(OutdatedEngine.version(engine: "0.9.0", app: "0.8.700"))
        XCTAssertNil(OutdatedEngine.version(engine: "dev", app: "0.8.700"))
        XCTAssertNil(OutdatedEngine.version(engine: "0.1.6", app: nil))
        XCTAssertNil(OutdatedEngine.version(engine: nil, app: "0.8.700"))
        XCTAssertNil(OutdatedEngine.appVersion)
    }
}
