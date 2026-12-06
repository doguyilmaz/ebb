import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct DiskMapInteractionTests {

    @Test func equivalentFolderSpellingsReplaceTheMapAndRetireItsMenu() throws {
        let root = try DiskMapRefinementFixture.configuration().root
        let first = "/scan/caf\u{e9}", second = "/scan/cafe\u{301}"
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            defer { view.detach() }
            var selected: FilePathSet = []
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            func show(_ folder: String) {
                view.configure(.init(root: root, base: folder, mode: mode, unique: false, age: false,
                                     now: 1, canGoUp: true, reduceMotion: true))
                view.layoutSubtreeIfNeeded()
            }
            show(first)
            let oldMenu = try menu(for: first + "/Shared.dat", in: view)
            let oldAdd = try #require(oldMenu.items.firstIndex { $0.title == "Add to cleanup" })
            show(second)
            oldMenu.performActionForItem(at: oldAdd)
            #expect(selected.isEmpty)
            #expect(view.renderingLayer(for: first + "/Shared.dat") == nil)
            let newMenu = try menu(for: second + "/Shared.dat", in: view)
            newMenu.performActionForItem(at: try #require(newMenu.items.firstIndex { $0.title == "Add to cleanup" }))
            #expect(selected == FilePathSet([second + "/Shared.dat"]))
        }
    }

    @Test func equivalentHardLinkNamesHaveIndependentMapActionsAndLayers() throws {
        let json = #"{"id":0,"name":"scan","kind":0,"alloc":100,"unique":100,"files":2,"children":[{"id":7,"name":"caf\u00e9.pdf","kind":1,"alloc":60,"unique":60,"files":1},{"id":7,"name":"cafe\u0301.pdf","kind":1,"alloc":40,"unique":40,"files":1}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        let paths = try #require(root.children).map { "/scan/" + $0.name }
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            var selected: FilePathSet = []
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            view.configure(.init(root: root, base: "/scan", mode: mode, unique: false, age: false, now: 1, canGoUp: false, reduceMotion: true))
            view.layoutSubtreeIfNeeded()
            let firstLayer = try #require(view.renderingLayer(for: paths[0]))
            let secondLayer = try #require(view.renderingLayer(for: paths[1]))
            #expect(firstLayer !== secondLayer)
            for path in paths {
                let menu = try menu(for: path, in: view)
                let add = try #require(menu.items.firstIndex { $0.title == "Add to cleanup" })
                menu.performActionForItem(at: add)
                #expect(selected.contains(path))
            }
            #expect(selected.count == 2)
            let remove = try menu(for: paths[1], in: view)
            remove.performActionForItem(at: try #require(remove.items.firstIndex { $0.title == "Remove from cleanup" }))
            #expect(selected.sortedPaths().map { Array($0.utf8) } == [Array(paths[0].utf8)])
            view.detach()
        }
    }

    @Test func everySummaryUsesItsOwningFolderAndNeverEntersCleanup() async throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = try makeView(mode: mode)
            var browsed: [String] = []
            var realActions: [String] = []
            var selected: FilePathSet = []
            view.showContents = { browsed.append($0) }
            view.open = { realActions.append($0) }; view.inspect = view.open
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            view.layoutSubtreeIfNeeded()
            let summaries = view.regions.filter { $0.part.node.isMapSummary }
            #expect(summaries.count == 2)
            for region in summaries {
                view.perform(.init(generation: view.generation, item: region.part.hoverItem), keyboard: false)
                let element = try #require(elements(view).first { $0.accessibilityLabel()?.hasPrefix(region.part.node.mapTitle + ",") == true })
                #expect(element.accessibilityPerformPress())
            }
            await drainAccessibility()
            #expect(browsed == Array(repeating: "/SampleDisk", count: 4))
            #expect(realActions.isEmpty)
            #expect(selected.isEmpty)
        }
    }

    @Test func aNestedSummaryUsesTheContainingFolderRatherThanTheMapRoot() throws {
        let initial = try DiskMapRefinementFixture.configuration()
        let summary = try #require(initial.root.children?.first { $0.kind == 4 })
        let json = #"{"id":0,"name":"SampleDisk","kind":0,"alloc":100,"unique":100,"files":2,"children":[{"id":2,"name":"Work","kind":0,"alloc":100,"unique":100,"files":2,"children":[{"id":2,"name":"2 small files","kind":4,"alloc":100,"unique":100,"files":2}]}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(.init(root: root, base: initial.base, mode: .sunburst, unique: false, age: false, now: initial.now, canGoUp: false, reduceMotion: true))
        var browsed: String?
        view.showContents = { browsed = $0 }; view.layoutSubtreeIfNeeded()
        let region = try #require(view.regions.first { $0.part.node.kind == summary.kind })
        view.perform(.init(generation: view.generation, item: region.part.hoverItem), keyboard: false)
        #expect(browsed == "/SampleDisk/Work")
    }

    @Test func anAccessibilityPressQueuedBeforeNavigationCannotActivateTheOldFolder() async throws {
        let view = try makeView()
        let old = try #require(elements(view).first { $0.accessibilityLabel()?.hasPrefix("Work,") == true })
        var opened: [String] = []
        view.open = { opened.append($0) }
        #expect(old.accessibilityPerformPress())
        view.configure(try workConfiguration()); view.layoutSubtreeIfNeeded()
        await drainAccessibility()
        #expect(opened.isEmpty)
    }

    @Test func retainedMenuCommandsCannotActAfterNavigationOrDisabling() throws {
        for transition in ["navigate", "disable", "detach"] {
            let view = try makeView(mode: .treemap)
            var actions: [String] = []
            var selected: FilePathSet = []
            view.open = { actions.append($0) }; view.inspect = view.open; view.reveal = view.open
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            let work = try #require(view.regions.first { $0.part.path == "/SampleDisk/Work" })
            let rect = work.shape.boundingBoxOfPath
            let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: CGPoint(x: rect.midX, y: rect.minY + 5), modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 0))
            let menu = try #require(view.contextMenu(event))
            #expect(menu.items.count == 3)
            if transition == "navigate" { view.configure(try workConfiguration(mode: .treemap)); view.layoutSubtreeIfNeeded() }
            else if transition == "disable" { view.setInteractive(false); view.setInteractive(true); view.layoutSubtreeIfNeeded() }
            else { view.detach() }
            for item in menu.items { if let selector = item.action { _ = NSApp.sendAction(selector, to: item.target, from: item) } }
            #expect(actions.isEmpty, "A retained menu must not act after \(transition)")
            #expect(selected.isEmpty)
        }
    }

    @Test func losingTheLiveLocationKeepsDetailsAndOnlyAllowsRemovingSelections() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = try makeView(mode: mode)
            let path = "/SampleDisk/Shared.dat"
            var live = true
            var selected: FilePathSet = []
            var inspected: [String] = []
            var revealed: [String] = []
            view.allowsLiveFileActions = { live }
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            view.inspect = { inspected.append($0) }
            view.reveal = { revealed.append($0) }
            let earlier = try menu(for: path, in: view)
            #expect(earlier.items.map(\.title) == ["Details", "Add to cleanup", "Show in Finder"])
            let builds = view.geometryBuilds

            live = false
            earlier.performActionForItem(at: 1)
            earlier.performActionForItem(at: 2)
            #expect(selected.isEmpty)
            #expect(revealed.isEmpty)
            let saved = try menu(for: path, in: view)
            #expect(saved.items.map(\.title) == ["Details"])
            saved.performActionForItem(at: 0)
            #expect(inspected == [path])

            view.highlight(try #require(view.regions.firstIndex { $0.part.path.utf8.elementsEqual(path.utf8) }))
            _ = view.handleKey(try key(49))
            #expect(selected.isEmpty)
            selected.insert(path)
            #expect(try menu(for: path, in: view).items.map(\.title) == ["Details", "Remove from cleanup"])
            _ = view.handleKey(try key(49))
            #expect(selected.isEmpty)
            #expect(view.geometryBuilds == builds)
        }
    }

    @Test func mapMenuKeepsTheDisplayedOperationWhenSelectionChanges() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = try makeView(mode: mode)
            let path = "/SampleDisk/Shared.dat"
            let unrelated = "/Another folder/keep"
            var selection: FilePathSet = [unrelated]
            view.cleanupSelection = Binding(get: { selection }, set: { selection = $0 })
            let add = try menu(for: path, in: view)
            #expect(add.items[1].title == "Add to cleanup")
            selection.insert(path)
            add.performActionForItem(at: 1)
            #expect(selection == [path, unrelated])

            selection.insert(path)
            let remove = try menu(for: path, in: view)
            #expect(remove.items[1].title == "Remove from cleanup")
            selection.remove(path)
            remove.performActionForItem(at: 1)
            #expect(selection == [unrelated])
        }
    }

    @Test func aNewInteractionRevisionRetiresCommandsWithoutChangingGeometry() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = try makeView(mode: mode)
            var selected: FilePathSet = []
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            let path = "/SampleDisk/Shared.dat"
            let earlier = try menu(for: path, in: view)
            let earlierAccessibility = elements(view).filter { $0.isAccessibilityEnabled() }
            #expect(!earlierAccessibility.isEmpty)
            let builds = view.geometryBuilds
            var refreshed = try #require(view.configuration)
            refreshed.interactionRevision += 1
            view.configure(refreshed)
            view.layoutSubtreeIfNeeded()
            earlier.performActionForItem(at: 1)
            #expect(selected.isEmpty)
            #expect(earlierAccessibility.allSatisfy { !$0.accessibilityPerformPress() })
            #expect(view.geometryBuilds == builds)
            let current = try menu(for: path, in: view)
            current.performActionForItem(at: 1)
            #expect(selected == [path])
        }
    }

    @Test func spaceTogglesOnlyTheHighlightedFileAndIgnoresKeyRepeatAndSummaries() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = try makeView(mode: mode)
            var selected: FilePathSet = ["/Another folder/keep"]
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })
            let path = "/SampleDisk/Shared.dat"
            view.highlight(try #require(view.regions.firstIndex { $0.part.path.utf8.elementsEqual(path.utf8) }))
            #expect(view.handleKey(try key(49)))
            #expect(selected == [path, "/Another folder/keep"])
            #expect(view.handleKey(try key(49, repeating: true)))
            #expect(!view.handleKey(try key(49, modifiers: .command)))
            #expect(selected == [path, "/Another folder/keep"])
            #expect(view.handleKey(try key(49)))
            #expect(selected == ["/Another folder/keep"])

            view.highlight(try #require(view.regions.firstIndex { $0.part.node.isMapSummary }))
            #expect(!view.handleKey(try key(49)))
            #expect(selected == ["/Another folder/keep"])
        }
    }

    @Test func mapMenuAndShiftReturnLocateTheCurrentBranchWithoutOpeningIt() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = try makeView(mode: mode)
            let folder = "/SampleDisk/Work"
            let file = folder + "/report.bin"
            var located: [String] = []
            view.locateContents = { located.append($0.path) }
            view.open = { _ in Issue.record("Locating a branch should leave the folder open") }
            view.inspect = { _ in Issue.record("Locating a branch should not open file details") }
            view.layoutSubtreeIfNeeded()
            let menu = try menu(for: file, in: view)
            let locate = try #require(menu.items.firstIndex { $0.title == "Show Branch in Contents" })
            menu.performActionForItem(at: locate)
            view.highlight(try #require(view.regions.firstIndex { $0.part.path == file }), animated: false)
            #expect(view.handleKey(try key(36, modifiers: .shift)))
            #expect(located == [folder, folder])
            view.setInteractive(false)
            menu.performActionForItem(at: locate)
            #expect(located == [folder, folder])
        }
    }

    @Test func storageAndBrowseMapsChangeWorkspaceSelectionWithoutRebuildingGeometry() throws {
        let store = try OverviewFixture.store()
        let snapshot = try #require(store.status?.last)
        let root = try #require(store.overviewSlice?.root)
        store.path = snapshot.root
        let browse = [ExplorerMode.sunburst, .treemap, .icicle].map { mode in
            AnyView(ExplorerChartSurface(store: store, root: root, base: snapshot.root, mode: mode, unique: false, age: false,
                revision: store.resultsRevision))
        }
        let workspaceMaps = [
            AnyView(DashboardMapView(store: store, snapshot: snapshot, revision: store.resultsRevision,
                                     slice: store.overviewSlice, phase: store.overviewPhase(.map))),
            AnyView(DashboardMapView(store: store, snapshot: snapshot, revision: store.resultsRevision,
                                     slice: store.overviewSlice, phase: store.overviewPhase(.map), expanded: true))
        ] + browse
        for (index, workspaceMap) in workspaceMaps.enumerated() {
            store.section = index < 2 ? .overview : .explore
            let (host, window) = AppLibraryFixture.mount(workspaceMap)
            defer { window.contentView = nil }
            let map = try #require(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
            let location = "/SampleDisk/Projects"
            let before = map.geometryBuilds
            let menu = try menu(for: location, in: map)
            let add = try #require(menu.items.firstIndex { $0.title == "Add to cleanup" })
            menu.performActionForItem(at: add)
            #expect(store.selectedPaths == [location])
            host.layoutSubtreeIfNeeded()
            #expect(map.geometryBuilds == before)
            let index = try #require(map.regions.firstIndex { $0.part.path == location })
            map.highlight(index, animated: false)
            #expect(map.handleKey(try key(49)))
            #expect(store.selectedPaths.isEmpty)
            host.layoutSubtreeIfNeeded()
            #expect(map.geometryBuilds == before)
        }
    }

    private func menu(for path: String, in view: DiskMapNSView) throws -> NSMenu {
        let index = try #require(view.regions.firstIndex { $0.part.path.utf8.elementsEqual(path.utf8) })
        let bounds = view.regions[index].shape.boundingBoxOfPath
        var grid: [CGPoint] = []
        for column in 1..<10 {
            let x = bounds.minX + bounds.width * CGFloat(column) / 10
            for row in 1..<10 {
                let y = bounds.minY + bounds.height * CGFloat(row) / 10
                grid.append(CGPoint(x: x, y: y))
            }
        }
        let point = try #require(grid.first { view.region(at: $0) == index })
        let windowPoint = view.convert(point, to: nil)
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: windowPoint, modifierFlags: [],
            timestamp: 0, windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 0))
        return try #require(view.contextMenu(event))
    }

    @Test func disabledMapsRetireOldActionsAndReenableWithFreshAccessibility() async throws {
        let view = try makeView()
        let old = try #require(elements(view).first { $0.accessibilityLabel()?.hasPrefix("Work,") == true })
        var opened: [String] = []
        view.open = { opened.append($0) }
        var readout: String?
        view.hover = { readout = $0?.path }
        view.highlight(try #require(view.regions.firstIndex { $0.part.path == "/SampleDisk/Work" }))
        #expect(readout == "/SampleDisk/Work")
        #expect(old.accessibilityPerformPress())
        view.setInteractive(false); view.layoutSubtreeIfNeeded()
        #expect(!view.readyForInteraction)
        #expect(readout == nil)
        #expect(view.toolTip == nil)
        #expect(view.regionLayers.allSatisfy { $0.opacity == 1 && $0.animation(forKey: "opacity") == nil })
        #expect(elements(view).allSatisfy { !$0.isAccessibilityEnabled() })
        view.setInteractive(true); view.layoutSubtreeIfNeeded()
        await drainAccessibility()
        #expect(opened.isEmpty)
        #expect(!old.accessibilityPerformPress())
        let current = try #require(elements(view).first { $0.accessibilityLabel()?.hasPrefix("Work,") == true })
        #expect(current.accessibilityPerformPress())
        await drainAccessibility()
        #expect(opened == ["/SampleDisk/Work"])
    }

    @Test func ringsMorphAfterPointerNavigationAndSettleImmediatelyAfterKeyboardNavigation() throws {
        for keyboard in [false, true] {
            let view = try makeView(reduceMotion: false)
            let index = try #require(view.regions.firstIndex { $0.part.path == "/SampleDisk/Work" })
            let child = try #require(view.renderingLayer(for: "/SampleDisk/Work/report.bin") as? DiskMapLayer)
            view.highlight(index, animated: !keyboard)
            if keyboard { #expect(view.handleKey(try key(36))) }
            else { view.perform(.init(generation: view.generation, item: view.regions[index].part.hoverItem), keyboard: false) }
            view.configure(try workConfiguration(reduceMotion: false)); view.layoutSubtreeIfNeeded()
            #expect(view.renderingLayer(for: "/SampleDisk/Work/report.bin") === child)
            if keyboard {
                #expect(child.animationKeys()?.isEmpty != false)
                #expect(child.nameText?.animationKeys()?.isEmpty != false)
                #expect(child.sizeText?.animationKeys()?.isEmpty != false)
            } else {
                let animation = try #require(child.animation(forKey: "folderPath"))
                #expect(animation.duration == 0.22)
                #expect(child.animation(forKey: "folderColor") != nil)
            }
        }
    }

    @Test func rectangularFolderNavigationCommitsTilesLabelsAndActionsTogether() throws {
        for mode in [ExplorerMode.treemap, .icicle] {
            let view = try makeView(mode: mode, reduceMotion: false)
            let index = try #require(view.regions.firstIndex { $0.part.path == "/SampleDisk/Work" })
            let requested = "/SampleDisk/Work"
            let file = requested + "/report.bin"
            let oldAction = DiskMapAction(generation: view.generation, item: view.regions[index].part.hoverItem)
            let reused = try #require(view.renderingLayer(for: file))
            let earlierBounds = view.bounds
            var opened: [String] = []
            var inspected: [String] = []
            var checked: FilePathSet = ["/SampleDisk/Shared.dat"]
            view.open = { opened.append($0) }
            view.inspect = { inspected.append($0) }
            view.cleanupSelection = Binding(get: { checked }, set: { checked = $0 })
            view.perform(oldAction, keyboard: false)

            view.configure(try workConfiguration(mode: mode, reduceMotion: false))
            view.layoutSubtreeIfNeeded()

            #expect(view.bounds == earlierBounds)
            #expect(view.pathMorph == nil)
            #expect(view.renderingLayer(for: file) === reused)
            #expect(view.regionLayers.allSatisfy { shape in
                shape.animationKeys()?.isEmpty != false && shape.nameText?.animationKeys()?.isEmpty != false &&
                    shape.sizeText?.animationKeys()?.isEmpty != false
            })
            view.perform(oldAction, keyboard: false)
            #expect(opened == [requested])
            let region = try #require(view.regions.first { $0.part.path == file })
            let point = CGPoint(x: region.shapeBounds.midX, y: region.shapeBounds.midY)
            let target = try #require(view.region(at: point))
            #expect(view.regions[target].part.path == file)
            view.perform(.init(generation: view.generation, item: view.regions[target].part.hoverItem), keyboard: false)
            #expect(inspected == [file])
            #expect(checked == ["/SampleDisk/Shared.dat"])
        }
    }

    @Test func enablingReduceMotionCancelsInFlightShapeAndLabelAnimations() throws {
        let view = try makeView(reduceMotion: false)
        view.configure(try workConfiguration(reduceMotion: false)); view.layoutSubtreeIfNeeded()
        #expect(view.regionLayers.contains { $0.animation(forKey: "folderPath") != nil })
        let builds = view.geometryBuilds
        view.configure(try workConfiguration(reduceMotion: true)); view.layoutSubtreeIfNeeded()
        #expect(view.geometryBuilds == builds)
        #expect(view.regionLayers.allSatisfy { shape in
            shape.animationKeys()?.isEmpty != false && shape.nameText?.animationKeys()?.isEmpty != false &&
                shape.sizeText?.animationKeys()?.isEmpty != false
        })
    }

    @Test func parentNavigationSupportsKeyboardInEveryMapAndTheSunburstAccessibilityCenter() async throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.configure(try workConfiguration(mode: mode)); view.layoutSubtreeIfNeeded()
            var opened: [String] = []
            view.open = { opened.append($0) }
            #expect(view.handleKey(try key(126, modifiers: .command)))
            if mode == .sunburst {
                let parent = try #require(elements(view).first { $0.accessibilityLabel() == "Parent folder" })
                #expect(parent.accessibilityPerformPress())
                await drainAccessibility()
            }
            #expect(opened == Array(repeating: "/SampleDisk", count: mode == .sunburst ? 2 : 1))
        }
    }

    @Test func returningToTheParentRestoresTheDepartedBranchAndLinkedReadout() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            let state = DiskMapHoverState()
            let child = try workConfiguration(mode: mode, reduceMotion: false)
            let parent = try DiskMapRefinementFixture.configuration(mode: mode, reduceMotion: false)
            state.configure(root: child.root, base: child.base)
            view.configure(child); view.connectHover(state); view.layoutSubtreeIfNeeded()
            var opened: [String] = []
            view.open = { opened.append($0) }

            #expect(view.handleKey(try key(126, modifiers: .command)))
            #expect(opened == [parent.base])
            state.configure(root: parent.root, base: parent.base)
            view.configure(parent); view.connectHover(state); view.layoutSubtreeIfNeeded()

            #expect(view.hovered.map { view.regions[$0].part.path } == child.base)
            #expect(state.current?.item.path == child.base)
            #expect(view.regionLayers.allSatisfy { $0.animation(forKey: "opacity") == nil })
            #expect(view.handleKey(try key(36)))
            #expect(opened == [parent.base, child.base])
        }
    }

    @Test func returningFromTheWorkspaceParentControlHighlightsTheDepartedBranchInEveryMap() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            let state = DiskMapHoverState()
            let child = try workConfiguration(mode: mode, reduceMotion: false)
            var parent = try DiskMapRefinementFixture.configuration(mode: mode, reduceMotion: false)
            state.configure(root: child.root, base: child.base)
            view.configure(child); view.connectHover(state); view.layoutSubtreeIfNeeded()
            var selection: FilePathSet = ["/Another folder/keep"]
            view.cleanupSelection = Binding(get: { selection }, set: { selection = $0 })
            let previousBounds = view.bounds

            state.configure(root: parent.root, base: parent.base)
            view.configure(parent); view.connectHover(state); view.layoutSubtreeIfNeeded()
            #expect(view.bounds == previousBounds)
            #expect(view.hovered.map { view.regions[$0].part.path } == child.base)
            #expect(state.current?.item.path == child.base)
            #expect((view.pathMorph != nil) == (mode == .sunburst))
            #expect(selection == ["/Another folder/keep"])

            state.configure(root: child.root, base: child.base)
            view.configure(child); view.connectHover(state); view.layoutSubtreeIfNeeded()
            parent.interactionRevision += 1
            state.configure(root: parent.root, base: parent.base)
            view.configure(parent); view.connectHover(state); view.layoutSubtreeIfNeeded()
            #expect(view.hovered == nil, "A new scan must not inherit the previous scan's chart highlight")
            #expect(state.current == nil)
        }
    }

    @Test func jumpingToAnAncestorLinksTheNearestBranchRowAndReadout() throws {
        let branch = "München — International Print Archive and Working Originals"
        let branchPath = "/SampleDisk/" + branch
        let ancestor = try JSONDecoder().decode(DiskNode.self, from: Data(#"""
            {"id":0,"name":"SampleDisk","kind":0,"alloc":11000,"unique":11000,"files":2,"children":[
              {"id":1,"name":"\#(branch)","kind":0,"alloc":7000,"unique":7000,"files":1,"children":[
                {"id":2,"name":"2026","kind":0,"alloc":7000,"unique":7000,"files":1,"children":[
                  {"id":3,"name":"report.bin","kind":1,"alloc":7000,"unique":7000,"files":1}]}]},
              {"id":4,"name":"Other.bin","kind":1,"alloc":4000,"unique":4000,"files":1}]}
            """#.utf8))
        let branchNode = try #require(ancestor.children?.first)
        let descendant = try #require(branchNode.children?.first)
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 512, height: 400))
            let state = DiskMapHoverState()
            let initial = DiskMapConfiguration(root: descendant, base: branchPath + "/2026", mode: mode,
                unique: false, age: false, now: 0, canGoUp: true, reduceMotion: true)
            let returned = DiskMapConfiguration(root: ancestor, base: "/SampleDisk", mode: mode,
                unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
            let row = DiskMapRowHighlightView()
            let caption = DiskMapCaptionView()
            defer { row.detach(); caption.detach(); view.detach() }
            state.configure(root: initial.root, base: initial.base)
            view.configure(initial); view.connectHover(state); view.layoutSubtreeIfNeeded()
            var selected = [branchPath + "/2026/report.bin"] as FilePathSet
            view.cleanupSelection = Binding(get: { selected }, set: { selected = $0 })

            state.configure(root: returned.root, base: returned.base)
            let context = try #require(state.contextID(root: returned.root, base: returned.base))
            row.configure(item: .init(node: branchNode, path: branchPath), state: state, context: context,
                          selected: false, color: .systemBlue, enabled: true)
            caption.configure(returned, state: state, enabled: true)
            view.configure(returned); view.connectHover(state); view.layoutSubtreeIfNeeded()

            #expect(view.hovered.map { view.regions[$0].part.path } == branchPath)
            #expect(row.linkedHighlight)
            #expect(caption.title.stringValue == branch)
            #expect(selected == [branchPath + "/2026/report.bin"])
            #expect(view.pathMorph == nil)
        }
    }

    private func makeView(mode: ExplorerMode = .sunburst, reduceMotion: Bool = true) throws -> DiskMapNSView {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(try DiskMapRefinementFixture.configuration(mode: mode, reduceMotion: reduceMotion)); view.layoutSubtreeIfNeeded()
        return view
    }
    private func workConfiguration(mode: ExplorerMode = .sunburst, reduceMotion: Bool = true) throws -> DiskMapConfiguration {
        let initial = try DiskMapRefinementFixture.configuration()
        let work = try #require(initial.root.children?.first { $0.name == "Work" })
        return .init(root: work, base: "/SampleDisk/Work", mode: mode, unique: false, age: false, now: initial.now, canGoUp: true, reduceMotion: reduceMotion)
    }
    private func elements(_ view: DiskMapNSView) -> [DiskMapAccessibilityElement] { (view.accessibilityChildren() ?? []).compactMap { $0 as? DiskMapAccessibilityElement } }
    private func key(_ code: UInt16, modifiers: NSEvent.ModifierFlags = [], repeating: Bool = false) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: repeating, keyCode: code))
    }
    private func drainAccessibility() async { await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } } }
}
