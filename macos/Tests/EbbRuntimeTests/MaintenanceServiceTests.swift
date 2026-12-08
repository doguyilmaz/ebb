import XCTest
@testable import EbbRuntime

final class MaintenanceServiceTests: XCTestCase {
    func testFailureInTheFirstStepPreventsTheRemainingRequest() async throws {
        let steps = RecordedMaintenanceSteps()
        let service = MaintenanceService(environment: [:], execute: { command in
            _ = await steps.record(command)
            throw MaintenanceError.failed(7)
        })
        do { try await service.run(.finderPreviews); XCTFail("A partial refresh must not succeed") }
        catch let error as MaintenanceError { XCTAssertEqual(error, .failed(7)) }
        let recorded = await steps.arguments
        XCTAssertEqual(recorded.count, 1)
    }

    func testBusyCancellationAndRetryPreserveWholeTaskOwnership() async throws {
        let started = expectation(description: "first step began")
        let steps = RecordedMaintenanceSteps()
        let service = MaintenanceService(environment: [:], execute: { command in
            if await steps.record(command) == 1 {
                started.fulfill()
                try await Task.sleep(nanoseconds: 10_000_000_000)
            }
        })
        let task = Task { try await service.run(.finderPreviews) }
        await fulfillment(of: [started], timeout: 2)
        do { try await service.run(.finderPreviews); XCTFail("A second refresh must not overlap the first") }
        catch let error as MaintenanceError { XCTAssertEqual(error, .busy) }
        task.cancel()
        do { try await task.value; XCTFail("The interrupted refresh must not succeed") }
        catch is CancellationError { }
        try await service.run(.finderPreviews)
        let recorded = await steps.arguments
        XCTAssertEqual(recorded.count, 3, "The canceled task must not send its second request; retry should run both requests")
        XCTAssertEqual(Array(recorded.suffix(2)), [["-r", "cache"], ["-r"]])
    }

    func testDemoGatePreventsEveryStepEvenWithAnInjectedExecutor() async throws {
        let service = MaintenanceService(environment: ["EBB_SANDBOX": "1"], execute: { _ in XCTFail("Demo must not reach the executor") })
        do { try await service.run(.finderPreviews); XCTFail("Demo must refuse maintenance") }
        catch let error as MaintenanceError { XCTAssertEqual(error, .demo) }
    }
}
