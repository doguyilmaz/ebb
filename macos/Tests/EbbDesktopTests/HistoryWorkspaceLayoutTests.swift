import AppKit
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct HistoryWorkspaceLayoutTests {
    @Test func fixedComparisonSpaceSurvivesDataLoadingFailureAndFilters() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var listHeight: CGFloat?
            for variant in ["normal", "loading", "error", "empty", "no-matches", "grew", "shrank", "long", "single", "no-history", "disconnected", "expanded", "expanded-single"] {
                let store = HistoryWorkspaceFixture.store(variant: variant)
                let panel = variant.hasPrefix("expanded") ? AnyView(ExpandedHistoryChart(store: store).padding(22)) : AnyView(HistoryWorkspacePanel(store: store, state: store.historyState))
                let (host, window) = AppLibraryFixture.mount(panel.font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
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
