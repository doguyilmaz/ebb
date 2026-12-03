import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BrewRecentResultsTests: XCTestCase {
    func testRemovedPackageAndCommandDiagnosticStayReachableAfterLaterChanges() async throws {
        let initial = try BrewFixture.inventory(count: 12)
        let removed = try XCTUnwrap(initial.packages.first { $0.canRemove })
        let other = try XCTUnwrap(initial.packages.first { $0.id != removed.id && $0.canPin })
        let after = BrewInventory(executable: initial.executable, packages: initial.packages.filter { $0.id != removed.id },
                                  readAt: Date(), catalogRefreshedAt: nil)
        var inventory = initial
        var mutations = 0
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: initial.executable, package: $0) },
            performWithProgress: { review, progress in
                await progress(.applying)
                mutations += 1
                if case .remove = review.action {
                    inventory = after
                    return after
                }
                throw BrewError.commandFailed(1, "The test package was locked")
            }, manage: { operation, package in
                let action: BrewReviewAction = operation == .remove ? .remove(package, .ready(preview: package.token)) : .pin(package)
                return BrewReview(executable: initial.executable, action: action)
            })
        await state.read()
        await state.prepare(.remove, for: removed)
        let removal = try XCTUnwrap(state.review)
        await state.perform(removal)
        let removedResult = try XCTUnwrap(state.lastPackageChange)
        XCTAssertEqual(removedResult.heading, "Removed")
        XCTAssertTrue(removedResult.confirmed)
        await state.prepare(.pin, for: other)
        let pin = try XCTUnwrap(state.review)
        await state.perform(pin)
        let failed = try XCTUnwrap(state.lastPackageChange)
        XCTAssertTrue(failed.errorMessage?.contains("The test package was locked") == true)
        await state.read()
        let checked = try XCTUnwrap(state.lastPackageChange)
        XCTAssertNotEqual(checked.id, failed.id)
        XCTAssertEqual(checked.errorMessage, failed.errorMessage)
        XCTAssertEqual(checked.resultSummary, "Pin version · Result not confirmed")
        XCTAssertNil(state.error)
        XCTAssertEqual(state.recentResults.map(\.package.id), [other.id, removed.id])
        state.showLastPackageChange(removedResult)
        XCTAssertEqual(state.selected?.id, removed.id)
        XCTAssertNil(state.installedPackage(removed.id))
        state.showLastPackageChange(failed)
        XCTAssertEqual(state.selected?.id, removed.id, "A superseded record cannot move selection")
        state.showLastPackageChange(checked)
        XCTAssertEqual(state.selected?.id, other.id)
        XCTAssertEqual(mutations, 2, "Opening results must not execute another command")

        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let (host, window) = AppLibraryFixture.mount(BrewRecentResults(state: state, close: {}),
                size: CGSize(width: 584, height: 374), appearance: NSAppearance(named: name))
            defer { window.contentView = nil }
            let labels = ["Recent package results", "Reported error", "Removed", "Done"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)))
            }
            if let dir = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"],
               let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let file = name == .aqua ? "results-light.png" : "results-dark.png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
            }
        }
    }
}
