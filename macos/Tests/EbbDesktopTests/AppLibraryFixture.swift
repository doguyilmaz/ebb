import AppKit
import EbbCore
import SwiftUI
@testable import EbbDesktop

@MainActor
enum AppLibraryFixture {
    static func app(_ index: Int, name: String? = nil) -> InstalledApp {
        let path = "/SampleDisk/Applications/App-\(index).app"
        return InstalledApp(name: name ?? "App \(index)", bundleId: "com.example.app\(index)", version: "2.4.1", path: path, bytes: UInt64(index + 1) * 1_048_576, alloc: UInt64(index + 1) * 1_048_576, apple: false, rootOwned: false, executable: "App", leftovers: [Target(path: "/SampleDisk/Library/Caches/com.example.app\(index)", bytes: 4096, alloc: 4096)], leftoverBytes: 4096)
    }
    static func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
    static func mount(_ view: some View, size: CGSize = CGSize(width: 1112, height: 704), appearance: NSAppearance? = nil) -> (NSHostingView<AnyView>, NSWindow) {
        let host = NSHostingView(rootView: AnyView(view.frame(width: size.width, height: size.height)))
        host.appearance = appearance
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        return (host, window)
    }
}
