import AppKit
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewLayoutTests {
    @Test func packageSearchCanExpandToTheFullInventoryWithItsQueryIntact() async throws {
        let inventory = try BrewFixture.inventory(count: 18)
        let state = BrewFixture.state(inventory)
        let store = BrewFixture.store(state)
        await state.read()
        state.query = "tool-0004"
        let (host, window) = AppLibraryFixture.mount(BrewView(store: store).environment(\.colorScheme, .dark),
            size: CGSize(width: 900, height: 600), appearance: NSAppearance(named: .darkAqua))
        defer { window.contentView = nil }
        let labels = ["No matching updates", "Search all installed", "Clear search"]
        let rendered = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        for label in labels { #expect(rendered[label] != nil, "Missing \(label)") }
        state.filter = .all
        #expect(state.query == "tool-0004" && state.selected?.name == "tool-0004")
    }

    @Test func workspaceKeepsItsNativeListFrameAcrossReadWorkAndFailure() async throws {
        for width in [900.0, 1112.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                var listFrame: CGRect?
                for variant in ["initial", "updates", "reviewable", "needs-attention", "long", "empty", "preparing", "running", "stopping", "failed", "casks", "two-installations", "demo"] {
                    let inventory = try BrewFixture.inventory(count: variant == "empty" ? 0 : 60, long: variant == "long", refreshed: variant == "updates")
                    let gate = ReviewResponseGate(endpoint: "perform")
                    let state = BrewState(read: { inventory }, prepare: { package in if variant == "preparing" { await gate.pause("perform") }; return BrewReview(executable: inventory.executable, package: package) }, performWithProgress: { _, _ in
                        if variant == "running" || variant == "stopping" { await gate.pause("perform") }
                        if variant == "failed" { throw BrewError.commandFailed(2, String(repeating: "Owned diagnostic. ", count: 500)) }
                        return inventory
                    }, discover: { variant == "two-installations" ? BrewInstallation.allCases : [] })
                    let store = BrewFixture.store(state, demo: variant == "demo")
                    if variant != "initial" { await state.read() }
                    if variant == "casks" { state.filter = .casks }
                    if variant == "reviewable" { state.showUpdates(.reviewable) }
                    if variant == "needs-attention" { state.showUpdates(.needsAttention) }
                    var work: Task<Void, Never>?
                    if variant == "preparing" { work = Task { await state.prepare(nil) }; await gate.waitUntilHeld() }
                    if ["running", "stopping", "failed"].contains(variant) {
                        await state.prepare(nil); let review = try #require(state.review)
                        if variant == "failed" { await state.perform(review) }
                        else { work = Task { await state.perform(review) }; await gate.waitUntilHeld(); if variant == "stopping" { state.requestStop() } }
                    }
                    let host = NSHostingView(rootView: BrewView(store: store).frame(width: width, height: 704).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame = CGRect(x: 0, y: 0, width: width, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                    do {
                        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                        let scroll = try #require(SourcesFixture.views(host).compactMap { $0 as? NativeFileScrollView }.first), table = try #require(scroll.documentView as? NSTableView)
                        let frame = host.convert(scroll.bounds, from: scroll)
                        if let listFrame { #expect(frame == listFrame) } else { listFrame = frame }
                        #expect(frame.height >= 350 && table.numberOfRows == state.listing.count)
                        #expect(SourcesFixture.views(table).compactMap { $0 as? BrewPackageCell }.count < 15)
                        if variant == "needs-attention" && width == 900 {
                            let titles = ["Reported", "Reviewable", "Needs attention"]
                            let spaceAboveList = CGRect(x: frame.minX, y: host.isFlipped ? frame.minY - 60 : frame.maxY,
                                                        width: frame.width, height: 60)
                            let labels = try RenderedViewText.frames(in: host, labels: titles, region: spaceAboveList)
                            for title in titles { #expect(labels[title] != nil, "Incomplete Homebrew scope label: \(title)") }
                        }
                        print("BREW_LAYOUT \(variant) \(name) \(width) list=\(frame) rows=\(table.numberOfRows)")
                        try render(host, name: "brew-\(variant)-\(name)-\(Int(width))")
                    } catch { window.contentView = nil; state.requestStop(); await gate.release(); await work?.value; throw error }
                    window.contentView = nil; state.requestStop(); await gate.release(); await work?.value
                }
            }
        }
    }
    @Test func nativeReviewFitsLongVersionMetadata() throws {
        let inventory = try BrewFixture.inventory(long: true), package = try #require(inventory.packages.first { $0.canUpgrade })
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for kind in ["catalog", "package"] {
                let review = BrewReview(executable: inventory.executable, package: kind == "catalog" ? nil : package)
                let host = NSHostingView(rootView: BrewReviewView(review: review, allowed: true, run: {}).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                #expect(host.bounds.width == 550 && host.bounds.height <= 680)
                print("BREW_REVIEW_LAYOUT \(kind) \(name) size=\(host.bounds.size)")
                try render(host, name: "brew-review-\(kind)-\(name)")
            }
        }
    }
    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_BREW_QA_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:])); try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
