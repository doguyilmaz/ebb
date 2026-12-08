import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct ServiceReviewLayoutTests {
    @Test func reviewsKeepTheirActionAreaAndLongDetailsInsideTheSheet() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for variant in ["checking", "update", "same", "stopped", "install", "uninstall", "recover", "legacy", "recovery-required", "sample", "long", "failed", "busy", "changed-client"] {
                let review = ServiceReviewFixture.review(variant)
                let state = ServiceReviewState { _ in if variant == "failed" { throw EbbClientError.http(status: 503, message: "Fixture service could not be checked", code: nil) }; return review }
                let store = EbbStore()
                let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: "service-layout")
                if variant != "recover" { store.connection = .ready(client) }
                if variant == "busy" { store.busyAction = "Fixture work" }
                state.open(try #require(ServiceAction(rawValue: review.action)), client: store.client)
                let request = try #require(state.request)
                if variant != "checking" { await state.check(request) }
                if variant == "changed-client" { store.connection = .ready(try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: "replacement-layout")) }
                let host = NSHostingView(rootView: ServiceReviewView(store: store, state: state, request: request, initiallyShowingDetails: variant == "long", confirm: { _ in Issue.record("render confirmed a service change") }).environment(\.colorScheme, scheme))
                #expect(host.fittingSize == CGSize(width: 520, height: 390))
                host.frame = CGRect(origin: .zero, size: host.fittingSize)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil; state.close() }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let scroll = try #require(OperationHistoryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                #expect(scroll.bounds.height >= 180 && scroll.bounds.height <= 270)
                if variant == "stopped" {
                    let text = try RenderedViewText.frames(in: host, labels: ["Start background service", "Restart background service", "Not running"])
                    #expect(text["Start background service"] != nil && text["Not running"] != nil && text["Restart background service"] == nil)
                }
                print("SERVICE_REVIEW_LAYOUT \(variant) \(appearance) sheet=\(host.bounds.size) scrollHeight=\(scroll.bounds.height)")
                try render(host, name: "service-review-\(variant)-\(appearance)")
            }
        }
    }
    @Test func serviceProgressAndBackgroundErrorsKeepTheCardAndOfflineRecoveryReachable() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var firstHeight: CGFloat?
            for variant in ["running", "waiting", "off", "stopped", "preparing", "stopping", "installing", "verifying", "restoring", "failed", "restored", "complete", "background-error"] {
                let store = EbbStore(); store.connection = .failed("Fixture connection unavailable")
                let daemon = ServiceReviewFixture.daemon(variant), service = ServiceReviewFixture.service(variant)
                let host = NSHostingView(rootView: ServiceSettingsView(store: store, serviceOnly: true, service: service, initialDaemon: daemon, initialChange: ServiceReviewFixture.change(variant)).frame(width: 612).font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                let size = host.fittingSize
                #expect(size.width == 612 && size.height < 420)
                if let firstHeight { #expect(size.height == firstHeight) } else { firstHeight = size.height }
                host.frame = CGRect(origin: .zero, size: size)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                print("SERVICE_CARD_LAYOUT \(variant) \(appearance) width=\(size.width) height=\(size.height)")
                try render(host, name: "service-card-\(variant)-\(appearance)")
            }
        }
    }
    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:])); try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name+".png"))
    }
}
