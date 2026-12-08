import AppKit
@testable import EbbDesktop
@testable import EbbRuntime
import SwiftUI
import Testing

@MainActor
struct AppUpdatesFirstReadTests {
    @Test func narrowFirstReadKeepsBothActionsInsideThePanel() throws {
        let view = AppUpdatesStart(readTitle: "Read installed versions", canRead: true, canRefresh: true,
                                   read: {}, refresh: {})
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 610, height: 390))
        defer { window.contentView = nil }
        let labels = ["Installed on this Mac", "Read installed versions", "Available updates", "Check for updates"]
        let painted = try RenderedViewText.frames(in: host, labels: labels)
        let frames = try labels.map { try #require(painted[$0]) }
        for frame in frames { #expect(host.bounds.contains(frame)) }
        for (first, second) in zip(frames, frames.dropFirst()) {
            #expect(host.isFlipped ? first.maxY < second.minY : second.maxY < first.minY)
        }
    }

    @Test func firstReadShowsWorkingStateUntilTheNativeListHasInventory() async throws {
        let value = try AppUpdateFixture.inventory(count: 12)
        let gate = ReviewResponseGate(endpoint: "inventory")
        var reads = 0
        let catalog = BrewState(read: {
            reads += 1
            await gate.pause("inventory")
            return value
        }, prepare: { BrewReview(executable: value.executable, package: $0) }, perform: { _ in value })
        let store = BrewFixture.store(catalog)
        store.showAppsPage(.updates)
        let (host, window) = AppLibraryFixture.mount(AppUpdatesView(store: store), size: CGSize(width: 860, height: 580))
        defer { window.contentView = nil }

        func table() -> NSTableView? {
            host.layoutSubtreeIfNeeded()
            return SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "brew" }
        }
        let anchor = "Other packages"
        let start = try #require(RenderedViewText.frames(in: host, labels: [anchor])[anchor])
        #expect(reads == 0 && table() == nil)
        let reading = Task { await catalog.read() }
        await gate.waitUntilHeld()
        let waiting = try? RenderedViewText.frames(in: host, labels: ["Reading Homebrew", "Installed on this Mac", anchor], retryMissing: true)
        let hadTableDuringRead = table() != nil
        await gate.release()
        await reading.value
        #expect(waiting?["Reading Homebrew"] != nil && waiting?["Installed on this Mac"] != nil)
        #expect(!hadTableDuringRead && reads == 1)
        #expect(table()?.numberOfRows == 4)
        let end = try #require(RenderedViewText.frames(in: host, labels: [anchor])[anchor])
        #expect(abs(end.midY - start.midY) <= 1)
        #expect(abs((waiting?[anchor]?.midY ?? -1) - start.midY) <= 1)
    }
}
