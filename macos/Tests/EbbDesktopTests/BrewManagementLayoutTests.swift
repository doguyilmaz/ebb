import AppKit
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewManagementLayoutTests {
    @Test func managementReviewsFitLongMetadataAndBoundTheDependentList() throws {
        let inventory = try BrewFixture.inventory(long: true), package = try #require(inventory.packages.first { $0.canPin })
        let actions: [(String, BrewReviewAction)] = [
            ("pin", .pin(package)), ("unpin", .unpin(package)),
            ("remove", .remove(package, .ready(preview: "Would uninstall owned fixture"))),
            ("blocked", .remove(package, .blocked(dependents: (0..<70).map { "studio/tools/dependent-client-\($0)" })))
        ]
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (variant, action) in actions {
                let review = BrewReview(executable: inventory.executable, action: action)
                let host = NSHostingView(rootView: BrewReviewView(review: review, allowed: true, run: {}).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                #expect(host.bounds.width == 550 && host.bounds.height <= 680)
                let scrollers = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                #expect(scrollers.allSatisfy { $0.scrollerStyle == .overlay && $0.verticalScroller?.controlSize == .small })
                #expect(scrollers.count == 1)
                if variant == "blocked" {
                    let scroll = try #require(scrollers.first)
                    let footer = ["Go back", "Remove package", "Installed dependents are keeping this package in place."]
                    let before = try RenderedViewText.frames(in: host, labels: footer)
                    #expect(before.count == footer.count)
                    let end = try #require(scroll.documentView).frame.height - scroll.contentSize.height
                    #expect(end > 0)
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: end))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    host.layoutSubtreeIfNeeded()
                    let after = try RenderedViewText.frames(in: host, labels: footer + ["dependent-client-69"])
                    #expect(after["dependent-client-69"] != nil)
                    for label in footer {
                        let initial = try #require(before[label])
                        let scrolled = try #require(after[label])
                        // OCR edge estimates can vary with the other text in
                        // the capture. Verify the same baseline and centre.
                        #expect(abs(initial.midX - scrolled.midX) <= 2)
                        #expect(abs(initial.midY - scrolled.midY) < 1)
                    }
                }
                print("BREW_MANAGEMENT_LAYOUT \(variant) \(name) size=\(host.bounds.size)")
                try render(host, name: "brew-management-\(variant)-\(name)")
            }
        }
    }
    @Test func completeRemovalPreviewRemainsSelectableInABoundedNativeScroller() throws {
        let host = NSHostingView(rootView: BrewRemovalPreviewView(text: String(repeating: "Would uninstall owned fixture /Library/Owned/Long path\n", count: 1000)))
        host.frame = CGRect(x: 0, y: 0, width: 540, height: 360)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host
        defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        let scroll = try #require(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        #expect((scroll.documentView?.bounds.height ?? 0) > scroll.contentSize.height)
        #expect(scroll.scrollerStyle == .overlay && scroll.verticalScroller?.controlSize == .small)
    }
    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_BREW_MANAGEMENT_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
