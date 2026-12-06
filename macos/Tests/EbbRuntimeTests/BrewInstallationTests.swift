import Foundation
import XCTest
@testable import EbbRuntime

final class BrewInstallationTests: XCTestCase {
    func testSwitchInvalidatesOldReviewAndSeparatesCatalogRefreshes() async throws {
        let data = try BrewTestInventory.data()
        let recorder = BrewCommandRecorder([data])
        let silicon = BrewInstallation.appleSilicon.executable
        let intel = BrewInstallation.intel.executable
        let service = BrewService(executable: silicon, home: "/owned/home", execute: recorder.run,
                                  installations: { BrewInstallation.allCases })

        let initial = try await service.inventory()
        XCTAssertEqual(initial.executable, silicon)
        let old = try await service.prepare(package: nil)
        try await service.selectInstallation(.intel)
        do { _ = try await service.perform(old); XCTFail("An old installation review must not run") }
        catch BrewError.staleReview {}
        let current = try await service.prepare(package: nil)
        let refreshed = try await service.perform(current)
        XCTAssertEqual(refreshed.executable, intel)
        XCTAssertNotNil(refreshed.catalogRefreshedAt)
        try await service.selectInstallation(.appleSilicon)
        let original = try await service.inventory()
        XCTAssertNil(original.catalogRefreshedAt)

        let calls = await recorder.calls
        XCTAssertEqual(calls.map(\.executable), [silicon, intel, intel, silicon])
        XCTAssertEqual(calls.filter { $0.arguments == ["update"] }.map(\.executable), [intel])
    }

    func testMissingBoundInstallationCannotFallBackAndSwitchCannotInterruptARead() async throws {
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()], holdAt: 0)
        let available = AvailableInstallations()
        let silicon = BrewInstallation.appleSilicon.executable
        let intel = BrewInstallation.intel.executable
        let service = BrewService(executable: silicon, home: "/owned/home", execute: recorder.run,
                                  installations: available.get)
        let read = Task { try await service.inventory() }
        await recorder.waitUntilHeld()
        do { try await service.selectInstallation(.intel); XCTFail("Cannot switch while a command owns the service") }
        catch BrewError.busy {}
        await recorder.release()
        _ = try await read.value
        available.keepIntelOnly()
        do { _ = try await service.inventory(); XCTFail("A read must stay in its bound installation") }
        catch BrewError.installationUnavailable(let unavailable) { XCTAssertEqual(unavailable, .appleSilicon) }
        try await service.selectInstallation(.intel)
        let next = try await service.inventory()
        XCTAssertEqual(next.executable, intel)
        let calls = await recorder.calls
        XCTAssertEqual(calls.map(\.executable), [silicon, intel])
    }

    func testStandardCommandsUseTheCorrespondingArchitectureOnAppleSilicon() {
        for (installation, architecture) in [(BrewInstallation.appleSilicon, "-arm64"), (.intel, "-x86_64")] {
            let command = BrewConfiguration.command(installation.executable, ["info"], appleSilicon: true)
            XCTAssertEqual(command.executable, "/usr/bin/arch")
            XCTAssertEqual(command.arguments, [architecture, installation.executable, "info"])
        }
        let nativeIntel = BrewConfiguration.command(BrewInstallation.intel.executable, ["info"], appleSilicon: false)
        XCTAssertEqual(nativeIntel.executable, BrewInstallation.intel.executable)
        XCTAssertEqual(nativeIntel.arguments, ["info"])
        XCTAssertNil(BrewInstallation(executable: "/alternate/bin/brew"))
    }
}

private final class AvailableInstallations: @unchecked Sendable {
    private let lock = NSLock()
    private var values = BrewInstallation.allCases

    func get() -> [BrewInstallation] { lock.withLock { values } }
    func keepIntelOnly() { lock.withLock { values = [.intel] } }
}
