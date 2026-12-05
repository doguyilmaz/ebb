import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct ReviewQueueLayoutTests {
    @Test func aSavedReviewTitleWrapsInsideTheSingleReviewViewport() {
        func rowHeight(_ title: String) -> CGFloat {
            let item = PlanItem(path: "/SampleDisk/Archives/" + title, title: title, safety: "caution",
                                action: FindingAction(kind: "trash"))
            let plan = Plan(id: "review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                            items: [item], bytes: 1_048_576, needsApproval: true)
            let row = ReviewQueueRow(review: PendingReview(plan: plan), open: {})
            return NSHostingView(rootView: row.frame(width: 376)).fittingSize.height
        }
        let short = rowHeight("Archive")
        let wrapped = rowHeight("Archive of working documents for the November photography project")
        #expect(wrapped > short)
        #expect(wrapped <= 92)
    }

    @Test func pendingAndFailedReadsKeepTheCachedReviewListInPlace() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for populated in [false, true] {
                var firstSize: CGSize?, firstList: CGRect?
                for variant in ["unloaded", "loading", "ready", "failed", "long-error", "open-error"] {
                    let store = EbbStore()
                    if populated {
                        store.reviews = (0..<2).map { index in
                            PendingReview(plan: Plan(id: "review-\(index)", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", items: [PlanItem(path: "/SampleDisk/Archives/Archive \(index).dmg", title: "Archive \(index).dmg", safety: "caution", action: FindingAction(kind: "trash"))], bytes: 1_048_576, needsApproval: true))
                        }
                    }
                    switch variant {
                    case "unloaded": store.reviewQueuePhase = .unloaded
                    case "loading": store.reviewQueuePhase = .loading(snapshot: populated)
                    case "failed": store.reviewQueuePhase = .failed(message: "Saved reviews could not be refreshed.", snapshot: populated)
                    case "long-error": store.reviewQueuePhase = .failed(message: String(repeating: "A long fixture diagnostic with a very long folder location and an unavailable review response.\n", count: 30), snapshot: populated)
                    case "open-error": store.reviewQueuePhase = .ready; store.reviewQueueError = "This review is no longer available."
                    default: store.reviewQueuePhase = .ready
                    }
                    let host = NSHostingView(rootView: ReviewQueuePopover(store: store, refreshOnAppear: false).environment(\.colorScheme, scheme))
                    let size = host.fittingSize
                    #expect(size.width == 420 && size.height < 500)
                    host.frame = CGRect(origin: .zero, size: size)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                    defer { window.contentView = nil }
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let scroll = try #require(OperationHistoryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                    let list = scroll.convert(scroll.bounds, to: host)
                    if let firstSize, let firstList { #expect(size == firstSize); #expect(list == firstList) }
                    else { firstSize = size; firstList = list }
                    print("REVIEW_QUEUE_LAYOUT \(variant) \(populated ? "cached" : "empty") \(appearance) size=\(size) list=\(list)")
                    try render(host, name: "review-queue-\(variant)-\(populated ? "cached" : "empty")-\(appearance)")
                }
            }
        }
    }
    @Test func longReviewDiagnosticsStayInABoundedSelectableSurface() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let host = NSHostingView(rootView: ReviewQueueDetailsView(message: String(repeating: "Saved review fixture diagnostic with a long location /SampleDisk/Projects/Archive/Prepared cleanup/related files.\n", count: 100)).environment(\.colorScheme, scheme))
            #expect(host.fittingSize == CGSize(width: 390, height: 220))
            host.frame = CGRect(origin: .zero, size: host.fittingSize)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }
            window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
            let scroll = try #require(OperationHistoryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            #expect(scroll.documentView!.bounds.height > scroll.bounds.height)
            try render(host, name: "review-queue-details-\(appearance)")
        }
    }
    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:])); try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name+".png"))
    }
}
