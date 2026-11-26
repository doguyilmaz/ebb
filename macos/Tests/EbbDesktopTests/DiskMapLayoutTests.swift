import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct DiskMapLayoutTests {
    @Test func mapsAndSummaryListsRenderAcrossAllModesAtTheWorkspaceMinimum() throws {
        let suite = "ebb.map-layout-test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
                for state in ["allocated", "unique", "age", "long", "expanded"] {
                    defaults.set(mode.rawValue, forKey: "explore.mode")
                    defaults.set(state == "unique", forKey: "explore.unique")
                    defaults.set(state == "age", forKey: "explore.age")
                    let store = try fixture(long: state == "long")
                    let panel = state == "expanded" ? AnyView(ExpandedExplorerChart(store: store).padding(22)) : AnyView(ExploreView(store: store))
                    let host = NSHostingView(rootView: panel.frame(width: 1112, height: 704).defaultAppStorage(defaults).font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame = CGRect(x: 0, y: 0, width: 1112, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                    window.contentView = host
                    defer { window.contentView = nil }
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let native = try #require(descendants(host).compactMap { $0 as? DiskMapNSView }.first)
                    #expect(native.configuration?.mode == mode)
                    #expect(native.configuration?.unique == (state == "unique"))
                    #expect(native.configuration?.age == (state == "age"))
                    #expect(native.bounds.height >= 400)
                    #expect(native.regions.allSatisfy { native.bounds.contains($0.shape.boundingBoxOfPath) })
                    if mode != .sunburst {
                        for (index, region) in native.regions.enumerated() {
                            let layer = native.regionLayers[index]
                            if let label = layer.nameText, !label.isHidden {
                                #expect(region.labelRect.insetBy(dx: -0.1, dy: -0.1).contains(label.frame))
                                let compact = mode == .icicle && region.labelRect.height < 24
                                #expect(label.fontSize == (compact ? 12 : 14))
                            }
                            if let size = layer.sizeText, !size.isHidden {
                                let label = try #require(layer.nameText)
                                #expect(region.labelRect.insetBy(dx: -0.1, dy: -0.1).contains(size.frame))
                                if size.alignmentMode == .right {
                                    #expect(mode == .icicle && !region.isBranch)
                                    #expect(size.frame.minY == label.frame.minY && size.frame.minX > label.frame.maxX)
                                } else {
                                    #expect(size.frame.minY > label.frame.maxY)
                                }
                            }
                        }
                    }
                    let labels = (native.accessibilityChildren() ?? []).compactMap { ($0 as? DiskMapAccessibilityElement)?.accessibilityLabel() }
                    #expect(labels.contains { $0.hasPrefix("Other items,") })
                    #expect(labels.contains { $0.hasPrefix("2 small files,") })
                    print("DISK_MAP_LAYOUT \(mode.rawValue) \(state) \(appearance) width=\(native.bounds.width) height=\(native.bounds.height) regions=\(native.regions.count)")
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        let png = try #require(bitmap.representation(using: .png, properties: [:]))
                        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("disk-map-\(mode.rawValue)-\(state)-\(appearance).png"))
                    }
                }
            }
        }
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }

    private func fixture(long: Bool) throws -> EbbStore {
        let configuration = try DiskMapRefinementFixture.configuration()
        func object(_ node: DiskNode) -> [String: Any] {
            var result: [String: Any] = ["id": node.id, "name": long && node.name == "Work" ? "Client projects — Müşteri arşivi 東京 — final deliverables and design references" : node.name, "kind": node.kind, "alloc": node.alloc * 16_777_216, "unique": node.unique * 16_777_216, "files": node.files]
            if let modified = node.modified { result["modified"] = modified }
            if let other = node.other { result["other"] = other }
            if let children = node.children { result["children"] = children.map(object) }
            return result
        }
        let slice = try JSONDecoder().decode(DiskSlice.self, from: JSONSerialization.data(withJSONObject: ["path": configuration.base, "root": object(configuration.root)]))
        let store = EbbStore()
        store.section = .explore; store.path = configuration.base; store.slice = slice
        store.status = Status(version: "0.8.18", scan: ScanState(running: false), last: Meta(id: "map-fixture", time: "2027-01-15T08:00:00Z", root: configuration.base), defaultRoot: configuration.base, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        return store
    }
}
