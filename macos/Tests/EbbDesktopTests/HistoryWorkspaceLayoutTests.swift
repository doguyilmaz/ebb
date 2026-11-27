import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct HistoryWorkspaceLayoutTests {
    @Test func coverageFollowsTheSelectedPairWithoutMovingTheNativeTable() throws {
        let first = HistoryWorkspaceFixture.from
        let second = HistoryWorkspaceFixture.to
        let limited = Meta(id: first.id, time: first.time, root: first.root, scanned: first.scanned,
            readCoverage: .init(skipped: 1))
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let store = HistoryWorkspaceFixture.store(variant: "normal")
            let state = store.historyState
            store.history = [second, limited]
            var tableFrame: CGRect?
            for (from, to, loading, label) in [
                (limited, second, true, "From scan had gaps"),
                (limited, second, false, "From scan had gaps"),
                (second, limited, false, "To scan had gaps"),
            ] {
                (state.from, state.to) = (from.id, to.id)
                state.comparisonKey = store.historyComparisonKey
                state.loading = loading
                state.diff = loading ? nil : DiffResponse(from: from, to: to)
                let panel = HistoryComparisonPanel(store: store, state: state, snapshots: store.history)
                let (host, window) = AppLibraryFixture.mount(panel.font(EbbTheme.body).foregroundStyle(EbbTheme.ink)
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper),
                    size: CGSize(width: 900, height: 550), appearance: NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let table = try #require(AppLibraryFixture.views(host).compactMap { $0 as? HistoryChangesContainer }.first)
                let frame = table.scroll.convert(table.scroll.bounds, to: host)
                if let tableFrame { #expect(frame == tableFrame) }
                else { tableFrame = frame }
                let labels = [label, "Available files may differ between scans", "Open in Browse"]
                    + (loading ? [] : ["No recorded differences"])
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels {
                    #expect(host.bounds.insetBy(dx: -1, dy: -1).contains(try #require(frames[label], "\(label)")))
                }
            }
        }
    }

    @Test func fixedComparisonSpaceSurvivesDataLoadingFailureAndFilters() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var listHeight: CGFloat?
            for variant in ["normal", "loading", "error", "empty", "no-matches", "grew", "shrank", "long", "single", "no-history", "disconnected", "expanded", "expanded-single"] {
                let store = HistoryWorkspaceFixture.store(variant: variant)
                let panel = variant.hasPrefix("expanded") ? AnyView(ExpandedHistoryChart(store: store).padding(22)) : AnyView(HistoryWorkspacePanel(store: store, state: store.historyState))
                let (host, window) = AppLibraryFixture.mount(panel.font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                if !["single", "no-history", "expanded", "expanded-single"].contains(variant) {
                    let table = try #require(AppLibraryFixture.views(host).compactMap { $0 as? HistoryChangesContainer }.first)
                    #expect(table.scroll.contentView.bounds.height >= 200)
                    if let listHeight { #expect(abs(table.scroll.contentView.bounds.height - listHeight) < 1) }
                    else { listHeight = table.scroll.contentView.bounds.height }
                    #expect(table.table.isEnabled == !["loading", "error", "disconnected"].contains(variant))
                    let count = ["loading", "error", "disconnected", "empty", "no-matches"].contains(variant) ? 0 : ["grew", "shrank"].contains(variant) ? 60 : 120
                    #expect(table.table.numberOfRows == count)
                    print("HISTORY_WORKSPACE_LAYOUT \(variant) \(appearance) listHeight=\(table.scroll.contentView.bounds.height) rows=\(table.table.numberOfRows)")
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let png = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("history-workspace-\(variant)-\(appearance).png"))
                }
            }
        }
    }
}
