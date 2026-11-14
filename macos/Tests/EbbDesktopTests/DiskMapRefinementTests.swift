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
