import AppKit
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BackgroundControlLayoutTests {
    @Test func nativeWorkspaceRetainsItsListFrameAcrossStatusAndErrorStates() async throws {
        for width in [900.0, 1112.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                var frame: CGRect?
                for variant in ["loaded", "paused", "long", "failed", "conflict", "initial", "empty", "partial"] {
                    let base = BackgroundWorkspaceFixture.inventory(count: ["empty", "partial"].contains(variant) ? 0 : 120, long: variant == "long")
                    let inventory = variant == "partial" ? BackgroundInventorySnapshot(items: [], unreadableSources: [.sharedAgents], limited: true, checkedAt: base.checkedAt) : base
                    let state = BackgroundItemsState(read: { inventory }, check: { _ in
                        if variant == "failed" { throw BackgroundControlError.unknownState }
                        if variant == "conflict" { throw BackgroundControlError.duplicateLabel("/Library/LaunchAgents/other-config.plist") }
                        return BackgroundWorkspaceFixture.launch(loaded: variant != "paused", allowed: variant != "paused")
                    }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in BackgroundWorkspaceFixture.launch() })
                    if variant != "initial" { await state.load() }
                    if let item = state.selected, variant != "initial" { await state.check(item) }
                    let store = EbbStore(backgroundItemsState: state)
                    let host = NSHostingView(rootView: BackgroundItemsView(store: store).frame(width: width, height: 704).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
                    host.frame = CGRect(x: 0, y: 0, width: width, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                    defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let scroll = try #require(SourcesFixture.views(host).compactMap { $0 as? NativeFileScrollView }.first)
                    let actual = host.convert(scroll.bounds, from: scroll)
                    if let frame { #expect(actual == frame) } else { frame = actual }
                    #expect(actual.width == 345 && actual.height > 350)
                    #expect(SourcesFixture.views(scroll).compactMap { $0 as? BackgroundItemCell }.count < 15)
                    if variant == "conflict" {
                        let location = try RenderedViewText.frames(in: host, labels: ["Other plist with this label", "other-config.plist"])
                        #expect(location["Other plist with this label"] != nil && location["other-config.plist"] != nil)
                        let region = CGRect(x: 346, y: 628, width: width - 346, height: 76)
                        let footer = try RenderedViewText.frames(in: host, labels: ["Check again", "Pause", "Resume"], region: region)
                        #expect(footer["Check again"] != nil && footer["Pause"] == nil && footer["Resume"] == nil)
                    }
                    try render(host, name: "helpers-\(variant)-\(name)-\(Int(width))")
                }
            }
        }
    }
    @Test func pauseAndResumeReviewsKeepBothPathsTogetherWithActionsOutsideTheScroll() throws {
        let item = try #require(BackgroundWorkspaceFixture.inventory(long: true).items.first)
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for action in [BackgroundControlAction.pause, .resume] {
                let host = NSHostingView(rootView: BackgroundControlReviewView(review: BackgroundWorkspaceFixture.review(action, item), allowed: true, run: {}).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                #expect(host.bounds.width == 550 && host.bounds.height <= 680)
                let scrollers = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                #expect(scrollers.count == 1 && scrollers.allSatisfy { $0.scrollerStyle == .overlay && $0.verticalScroller?.controlSize == .small })
                let controls = try RenderedViewText.frames(in: host, labels: ["Configuration", "Target program", "Go back"])
                #expect(controls["Configuration"] != nil && controls["Target program"] != nil && controls["Go back"] != nil)
                try render(host, name: "helper-review-\(action == .pause ? "pause" : "resume")-\(name)")
            }
        }
    }
    @Test func reviewingAHelperWithSeveralAppReferencesShowsTheAccountWideImpact() throws {
        let item = BackgroundItem(path: "/Users/demo/Library/LaunchAgents/com.example.export.plist",
                                  label: "com.example.export", executable: "/Applications/Studio.app/Contents/MacOS/Export",
                                  scope: .userAgents, status: .targetFound,
                                  applicationReferences: [.program(applicationPath: "/Applications/Studio.app"),
                                                          .argument(applicationPath: "/Applications/Studio Photos.app")])
        #expect(BackgroundItemFilter.review.includes(item))
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let host = NSHostingView(rootView: BackgroundControlReviewView(review: BackgroundWorkspaceFixture.review(.pause, item),
                                      allowed: true, run: {}).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
            host.frame.size = host.fittingSize
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
            window.contentView = host
            defer { window.contentView = nil }
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            let labels = ["Studio Photos", "Configuration", "Target program", "Pause helper"]
            let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            #expect(labels.allSatisfy { frames[$0] != nil })
            try render(host, name: "several-apps-\(name)")
        }
    }

    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_HELPER_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:])); try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
