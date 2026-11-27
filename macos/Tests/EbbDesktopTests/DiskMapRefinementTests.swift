import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct DiskMapRefinementTests {
    @Test func folderColorsMatchTheContentsListAndRemainStableAcrossWeightModes() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            for unique in [false, true] {
                let configuration = try DiskMapRefinementFixture.configuration(mode: mode, unique: unique)
                let regions = DiskMapGeometry.regions(configuration, size: CGSize(width: 800, height: 600))
                let work = try #require(regions.first { $0.part.path == "/SampleDisk/Work" })
                #expect(work.part.colorIndex == 2, "Use the original sibling slot; zero-weight/summarized siblings must not shift folder colors")
            }
        }
    }

    @Test func rectangularMapsKeepTwelveDistinctBranchColorsInBothAppearances() throws {
        for dark in [false, true] {
            for mode in [ExplorerMode.treemap, .icicle] {
                let configuration = try DenseDiskMapFixture.configuration(mode: mode)
                let regions = DiskMapGeometry.regions(configuration, size: CGSize(width: 1000, height: 800))
                let folders = regions.filter { $0.part.depth == 1 }
                let listing = ExploreFolderEntry.listing(root: configuration.root, base: configuration.base, query: "", unique: false, order: .name)
                #expect(folders.count == 12)
                let rowSlots = Dictionary(uniqueKeysWithValues: listing.map { ($0.path, $0.paletteIndex) })
                let swatches = folders.map { region in
                    #expect(rowSlots[region.part.path] == region.part.colorIndex)
                    return EbbTheme.resolved(EbbTheme.nativeMapBranchColor(region.part.colorIndex, mode: mode), dark: dark)
                }
                #expect(Set(swatches).count == folders.count)
            }
            #expect(EbbTheme.resolved(EbbTheme.nativeMapBranchColor(0, mode: .sunburst), dark: dark) ==
                    EbbTheme.resolved(EbbTheme.nativeMapBranchColor(8, mode: .sunburst), dark: dark))
        }
    }

    @Test func appearanceOnlyConfigurationChangesKeepGeometryAndHover() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(try DiskMapRefinementFixture.configuration())
        view.layoutSubtreeIfNeeded()
        var readout: String?
        view.hover = { readout = $0?.path }
        let index = try #require(view.regions.firstIndex { $0.part.path == "/SampleDisk/Work" })
        view.highlight(index)
        let previous = try #require(view.regions.first?.shape)
        let builds = view.geometryBuilds
        view.configure(try DiskMapRefinementFixture.configuration(age: true))
        view.layoutSubtreeIfNeeded()
        #expect(view.geometryBuilds == builds)
        #expect(view.regions.first?.shape === previous)
        #expect(readout == "/SampleDisk/Work")
    }

    @Test func rectangularMapsUseDistinctFolderTintsForMatchingDescendants() throws {
        let folders = ["Delivery", "Editorial", "Visuals", "Audio", "Photography", "Source", "Drafts", "Research"]
        let nodes = folders.enumerated().map { index, name in
            ["id": index + 2, "name": name, "kind": 0, "alloc": 300, "unique": 300, "files": 3,
             "children": (1...3).map { file in
                 ["id": 10 * (index + 2) + file, "name": "Frame-\(file).mov", "kind": 1,
                  "alloc": 100, "unique": 100, "files": 1, "modified": 1_700_000_000] as [String: Any]
             }] as [String: Any]
        }
        let bytes = folders.count * 300
        let projects: [String: Any] = ["id": 1, "name": "Projects", "kind": 0, "alloc": bytes, "unique": bytes,
                                      "files": folders.count * 3, "children": nodes]
        let reference: [String: Any] = ["id": 99, "name": "Reference.pdf", "kind": 1, "alloc": 300, "unique": 300, "files": 1]
        let root = try JSONDecoder().decode(DiskNode.self, from: JSONSerialization.data(withJSONObject: [
            "id": 0, "name": "Studio", "kind": 0, "alloc": bytes + 300, "unique": bytes + 300,
            "files": folders.count * 3 + 1, "children": [projects, reference]
        ]))
        let base = "/Studio"
        for size in [CGSize(width: 615, height: 510), CGSize(width: 805, height: 575)] {
            for dark in [false, true] {
                for mode in [ExplorerMode.treemap, .icicle] {
                    let view = DiskMapNSView(frame: CGRect(origin: .zero, size: size))
                    view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    defer { view.detach() }
                    func configure(age: Bool) {
                        view.configure(.init(root: root, base: base, mode: mode, unique: false, age: age,
                                             now: 1_750_000_000, canGoUp: false, reduceMotion: true))
                        view.layoutSubtreeIfNeeded()
                    }
                    func color(_ path: String) throws -> NSColor {
                        let layer = try #require(view.renderingLayer(for: path) as? DiskMapLayer)
                        return try #require(layer.fillColor.flatMap(NSColor.init(cgColor:)))
                    }
                    configure(age: false)
                    let folderPaths = folders.map { base + "/Projects/" + $0 }
                    let filePaths = folderPaths.map { $0 + "/Frame-1.mov" }
                    let folderFills = try folderPaths.map(color)
                    let fileFills = try filePaths.map(color)
                    if size.width == 615, let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                        window.appearance = view.appearance
                        window.contentView = view
                        defer { window.contentView = nil }
                        window.layoutIfNeeded()
                        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                        view.cacheDisplay(in: view.bounds, to: bitmap)
                        let png = try #require(bitmap.representation(using: .png, properties: [:]))
                        let filename = "folder-tints-\(mode.rawValue)-\(dark ? "dark" : "light").png"
                        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(filename))
                    }
                    #expect(Set(folderFills).count == folders.count)
                    #expect(Set(fileFills).count == folders.count)
                    if mode == .icicle, size.height == 575 {
                        for path in filePaths {
                            let index = try #require(view.regions.firstIndex { $0.part.path == path })
                            let layer = view.regionLayers[index]
                            let name = try #require(layer.nameText)
                            let amount = try #require(layer.sizeText)
                            #expect(!name.isHidden && !amount.isHidden)
                            #expect(name.string as? String == "Frame-1.mov")
                            #expect(name.fontSize == 12 && amount.alignmentMode == .right)
                            #expect(view.regions[index].shapeBounds.contains(name.frame))
                            #expect(view.regions[index].shapeBounds.contains(amount.frame))
                        }
                    }
                    #expect(try Set((1...3).map { try color(folderPaths[0] + "/Frame-\($0).mov") }).count == 3)
                    #expect(view.regions.filter { $0.part.depth > 1 }.allSatisfy { $0.part.colorIndex == 0 })
                    let builds = view.geometryBuilds
                    configure(age: true)
                    let ageColors = try filePaths.map(color)
                    #expect(Set(ageColors).count == 1)
                    #expect(view.geometryBuilds == builds)
                    configure(age: false)
                    #expect(try filePaths.map(color) == fileFills)
                }
            }
        }
    }

    @Test func refinementsOfTheDisplayedFolderCommitWithoutNavigationMotion() throws {
        let previewJSON = #"{"id":0,"name":"SampleDisk","kind":0,"alloc":1000,"unique":700,"files":6,"children":[{"id":2,"name":"Work","kind":0,"alloc":500,"unique":400,"files":1}]}"#
        let preview = try JSONDecoder().decode(DiskNode.self, from: Data(previewJSON.utf8))
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let detail = try DiskMapRefinementFixture.configuration(mode: mode, reduceMotion: false)
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.configure(.init(root: preview, base: detail.base, mode: mode, unique: detail.unique, age: detail.age,
                                 now: detail.now, canGoUp: detail.canGoUp, reduceMotion: detail.reduceMotion))
            view.layoutSubtreeIfNeeded()
            let work = try #require(view.renderingLayer(for: "/SampleDisk/Work"))
            let builds = view.geometryBuilds

            view.configure(detail)
            view.layoutSubtreeIfNeeded()
            #expect(view.geometryBuilds == builds + 1)
            #expect(view.renderingLayer(for: "/SampleDisk/Work") === work)
            #expect(view.regions.contains { $0.part.path == "/SampleDisk/Work/report.bin" })
            #expect(view.pathMorph == nil)
            #expect(view.regionLayers.allSatisfy { $0.animation(forKey: "folderPath") == nil })

            view.configure(try DiskMapRefinementFixture.configuration(mode: mode, unique: true, reduceMotion: false))
            view.layoutSubtreeIfNeeded()
            #expect(view.pathMorph != nil, "Changing byte weighting is an explicit map action")
        }
    }

    @Test func aRetiredAccessibilityElementCannotNavigateTheNewMap() async throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let initial = try DiskMapRefinementFixture.configuration()
        view.configure(initial); view.layoutSubtreeIfNeeded()
        let retired = try #require((view.accessibilityChildren() ?? []).compactMap { $0 as? DiskMapAccessibilityElement }.first { $0.accessibilityLabel()?.contains("Work") == true })
        let work = try #require(initial.root.children?.first { $0.name == "Work" })
        view.configure(DiskMapConfiguration(root: work, base: "/SampleDisk/Work", mode: .sunburst, unique: false, age: false, now: initial.now, canGoUp: true, reduceMotion: true))
        view.layoutSubtreeIfNeeded()
        var opened: [String] = []
        view.open = { opened.append($0) }
        _ = retired.accessibilityPerformPress()
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(opened.isEmpty, "An old AX client must not take the current map back to a stale folder")
    }

    @Test func summariesAreAvailableToAccessibilityAsWellAsPointerUsers() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(try DiskMapRefinementFixture.configuration()); view.layoutSubtreeIfNeeded()
        let labels = (view.accessibilityChildren() ?? []).compactMap { ($0 as? DiskMapAccessibilityElement)?.accessibilityLabel() }
        #expect(labels.contains { $0.localizedCaseInsensitiveContains("small files") })
        #expect(labels.contains { $0.localizedCaseInsensitiveContains("other") })
    }

    @Test func dismantlingARetainedNativeViewReleasesItsCallbackOwner() throws {
        weak var released: EbbStore?
        var retained: DiskMapNSView?
        autoreleasepool {
            let owner = EbbStore()
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.open = { owner.path = $0 }
            released = owner; retained = view
            NativeDiskMap.dismantleNSView(view, coordinator: ())
        }
        #expect(retained != nil)
        #expect(released == nil)
    }
}
