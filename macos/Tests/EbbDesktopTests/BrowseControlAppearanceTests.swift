import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseControlAppearanceTests: XCTestCase {
    func testWorkspaceSearchFieldsUseTintedSurfacesAcrossAppearances() throws {
        let store = try OverviewFixture.store()
        let workspaces: [(String, String, AnyView)] = [
            ("apps", "Find an app", AnyView(InstalledAppsLibraryPane(store: store, state: store.appsState,
                activity: AppActivity(runningPaths: []), freshness: AppLibraryFreshnessState(), exporting: false,
                export: { _, _, _ in }))),
            ("homebrew", "Find a package", AnyView(BrewView(store: store))),
            ("cleanup", "Find item or path", AnyView(FindingsView(store: store)))
        ]
        for (name, prompt, workspace) in workspaces {
            for (theme, scheme, appearanceName) in [("light", ColorScheme.light, NSAppearance.Name.aqua),
                                                     ("dark", ColorScheme.dark, NSAppearance.Name.darkAqua)] {
                let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
                let (host, window) = AppLibraryFixture.mount(workspace.font(EbbTheme.body)
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper),
                    size: CGSize(width: 1112, height: 704), appearance: appearance)
                defer { window.contentView = nil }
                let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }
                    .first { $0.accessibilityLabel() == prompt })
                XCTAssertNil(field.currentEditor())
                let control = try XCTUnwrap(field.superview as? SearchFieldControl)
                let frame = control.convert(control.bounds, to: host)
                XCTAssertEqual(frame.height, 24, accuracy: 0.5)
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let point = CGPoint(x: frame.maxX - 30, y: host.isFlipped ? frame.midY : host.bounds.maxY - frame.midY)
                let surface = try color(in: bitmap, point: point, size: host.bounds.size)
                XCTAssertLessThan(surface.redComponent, scheme == .dark ? 0.40 : 0.97, "\(name) \(theme) search well")
                XCTAssertLessThan(abs(surface.blueComponent - surface.redComponent), 0.03,
                                  "\(name) \(theme) search well should stay neutral")
                print("SEARCH_LAYOUT \(name) \(theme) field=\(frame) surface=\(surface)")
                if let directory = ProcessInfo.processInfo.environment["EBB_SEARCH_RENDER_DIR"] {
                    let file = URL(fileURLWithPath: directory).appendingPathComponent("\(name)-\(theme).png")
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
                }
            }
        }
    }

    func testBrowseControlsUseQuietSurfacesAcrossAppearances() throws {
        let suite = "ebb.browse-controls." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(ExplorerMode.files.rawValue, forKey: "explore.mode")
        defaults.set(100, forKey: "explore.fileMinimum")
        defaults.set(0, forKey: "explore.fileAge")

        for dark in [false, true] {
            let store = try OverviewFixture.store()
            let session = URLSessionConfiguration.ephemeral
            session.protocolClasses = [DesktopURLProtocol.self]
            store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!,
                                                    token: "owned-fixture", session: URLSession(configuration: session)))
            store.engineCapabilities.insert("large-file-kinds-v1")
            store.section = .explore
            store.slice = store.overviewSlice
            store.path = "/SampleDisk"
            let client = try XCTUnwrap(store.client)
            let scan = try XCTUnwrap(store.status?.last?.id)
            let request = LargeFilesQuery(path: store.path, scanID: scan, revision: store.resultsRevision,
                                          client: ObjectIdentifier(client), minimumBytes: 100 << 20, olderThanDays: 0)
            store.exploreState.largeFiles = .ready(request, [
                FileItem(path: "/SampleDisk/Projects/Studio archive.zip", name: "Studio archive.zip", kind: "file",
                         alloc: 600_000_000, bytes: 600_000_000, files: 1, modified: 1_761_250_000),
                FileItem(path: "/SampleDisk/Downloads/Camera masters.mov", name: "Camera masters.mov", kind: "file",
                         alloc: 300_000_000, bytes: 300_000_000, files: 1, modified: 1_757_000_000)
            ])
            let view = EbbWorkspaceView(store: store).defaultAppStorage(defaults)
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1200, height: 740),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }

            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let shell = try XCTUnwrap(field.superview as? SearchFieldControl)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let frame = shell.convert(shell.bounds, to: host)
            XCTAssertEqual(frame.height, 24, accuracy: 1)
            XCTAssertEqual(frame.width, 200, accuracy: 1)
            XCTAssertEqual(field.placeholderAttributedString?.string, "Filter this folder")
            XCTAssertEqual(field.accessibilityLabel(), "Filter this folder")
            let fieldY = host.isFlipped ? frame.midY : host.bounds.maxY - frame.midY
            let fieldSurface = try color(in: bitmap, point: CGPoint(x: frame.maxX - 20, y: fieldY), size: host.bounds.size)
            let modeSurface = try color(in: bitmap, point: CGPoint(x: 439, y: fieldY), size: host.bounds.size)
            XCTAssertEqual(fieldSurface.redComponent, modeSurface.redComponent, accuracy: 0.01)
            XCTAssertEqual(fieldSurface.greenComponent, modeSurface.greenComponent, accuracy: 0.01)
            XCTAssertEqual(fieldSurface.blueComponent, modeSurface.blueComponent, accuracy: 0.01)
            XCTAssertLessThan(fieldSurface.redComponent, dark ? 0.35 : 0.97, "The inactive field and mode rail use the tinted surface.")
            if let directory = ProcessInfo.processInfo.environment["EBB_BROWSE_CONTROLS_RENDER_DIR"] {
                let path = URL(fileURLWithPath: directory).appendingPathComponent(dark ? "dark.png" : "light.png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: path)
            }
        }
    }

    func testBrowseSearchRetainsNativeEditingAndDrawsFocusInPlace() throws {
        var query = ""
        let coordinator = SearchFieldCoordinator(text: Binding(get: { query }, set: { query = $0 }))
        let field = NativeSearchField.makeField(coordinator: coordinator)
        let shell = SearchFieldControl(field: field)
        let frame = CGRect(x: 0, y: 0, width: 200, height: 24)
        let window = FocusWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = shell
        defer { coordinator.detach(); window.contentView = nil }

        shell.frame = frame
        shell.layoutSubtreeIfNeeded()
        let initialFrame = field.frame
        let inactive = try edge(of: shell)
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        XCTAssertTrue(window.firstResponder === editor)
        let cell = try XCTUnwrap(field.cell as? NSSearchFieldCell)
        let textBounds = cell.searchTextRect(forBounds: field.bounds)
        let textOrigin = field.convert(editor.textContainerOrigin, from: editor)
        XCTAssertGreaterThanOrEqual(textOrigin.x, textBounds.minX, "The field editor must start within the native text area.")
        let focused = try edge(of: shell)
        XCTAssertGreaterThan(focused.blueComponent - focused.redComponent, 0.15)
        XCTAssertGreaterThan(abs(focused.redComponent - inactive.redComponent), 0.1)
        XCTAssertEqual(field.frame, initialFrame)

        editor.insertText("Archive", replacementRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(query, "Archive")
        XCTAssertTrue(window.makeFirstResponder(nil))
        XCTAssertNil(field.currentEditor())
        let restored = try edge(of: shell)
        XCTAssertEqual(restored.redComponent, inactive.redComponent, accuracy: 0.01)
        XCTAssertEqual(restored.blueComponent, inactive.blueComponent, accuracy: 0.01)
        XCTAssertEqual(field.frame, initialFrame)

        try XCTUnwrap(cell.cancelButtonCell).performClick(field)
        XCTAssertEqual(query, "")
        XCTAssertEqual(field.stringValue, "")
    }

    private func edge(of view: NSView) throws -> NSColor {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return try color(in: bitmap, point: CGPoint(x: view.bounds.midX, y: 0), size: view.bounds.size)
    }

    private func color(in bitmap: NSBitmapImageRep, point: CGPoint, size: CGSize) throws -> NSColor {
        let x = Int(point.x * CGFloat(bitmap.pixelsWide) / size.width)
        let y = Int(point.y * CGFloat(bitmap.pixelsHigh) / size.height)
        return try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
    }

    private final class FocusWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }
}
