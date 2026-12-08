import Foundation
import Testing
@testable import EbbCore

struct PlanExpiryTests {
    @Test(arguments: ["2100-01-01T00:00:00Z", "2100-01-01T00:00:00.123456789Z", "2100-01-01T03:00:00+03:00"])
    func acceptsFutureGoTimestamps(_ timestamp: String) {
        #expect(Plan(id: "fixture", created: "", expires: timestamp, source: "ui").isUnexpired)
    }

    @Test(arguments: ["", "not-a-date", "1970-01-01T00:00:00Z"])
    func refusesExpiredOrUnreadableReviews(_ timestamp: String) {
        #expect(!Plan(id: "fixture", created: "", expires: timestamp, source: "ui").isUnexpired)
    }
}
