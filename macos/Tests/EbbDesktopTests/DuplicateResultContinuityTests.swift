import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateResultContinuityTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    func testChangedPreviewLocksOnlyItsMatchAndReportsIt() async throws {
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.supportsVerifiedDuplicateRemoval = true
        store.engineCapabilities = ["duplicate-copy-selection-v1"]
        let affected = stampedGroup("Studio", offset: 11, fileExtension: "pdf")
        let stable = stampedGroup("Archive", offset: 21, fileExtension: "pdf")
        let result = DuplicateResult(root: "/SampleDisk", time: "shown", groups: [affected, stable], verification: "stable-files-v1")
        store.duplicates = .init(result: result)
        let choices = store.duplicateChoices
        choices.focus(affected, copy: affected.copies[1].path)
        let revision = choices.resultRevision
        let suite = "ebb.preview-changed." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "duplicates.comparison")
        defer { defaults.removePersistentDomain(forName: suite) }
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle())
                .defaultAppStorage(defaults).environment(\.colorScheme, scheme).background(EbbTheme.paper), size: CGSize(width: 1112, height: 704),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            choices.markPreviewChanged(in: affected, revision: revision)
            choices.include(true, group: affected, revision: revision)
            choices.keep(affected.copies[1].path, in: affected)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let labels = ["3 recorded copies", "Search again to review", "Review extras in 1 included match"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            XCTAssertEqual(choices.reviewDraft.skippedGroups, [affected.id])
            XCTAssertNil(choices.kept[affected.id])
            XCTAssertEqual(choices.comparison(in: affected)?.path, affected.copies[1].path)
            choices.showingExpandedCopies = true
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let row = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCopyRowCell }
                .first(where: { $0.nameCell.toolTip == affected.copies[1].path }))
            XCTAssertFalse(row.keepCell.button.isEnabled)
            XCTAssertFalse(row.reviewCell.button.isEnabled)
            XCTAssertTrue(row.metadataCell.size.isHidden)
            if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("preview-changed-\(scheme == .dark ? "dark" : "light").png"))
            }
        }

        let replacement = stampedGroup("Studio", offset: 11, modified: 2, fileExtension: "pdf")
        store.duplicates = .init(result: .init(root: result.root, time: "checked", groups: [replacement, stable],
                                               verification: result.verification))
        choices.markPreviewChanged(in: replacement, revision: revision)
        XCTAssertTrue(choices.previewChangedMatches.isEmpty)
        XCTAssertEqual(choices.changedMatches, [replacement.id])
        choices.include(true, group: replacement, revision: choices.resultRevision)
        XCTAssertTrue(choices.skippedGroups.isEmpty)
    }
    func testRepeatingVerifiedSearchRetainsChoicesAndSkipsAnEditedMatchWhoseFilesChanged() throws {
        let store = try OverviewFixture.store()
        let stable = stampedGroup("Stable", offset: 1)
        let changed = stampedGroup("Changed", offset: 11)
        let previouslySkipped = stampedGroup("Skipped", offset: 21)
        let unedited = stampedGroup("Untouched", offset: 31)
        let first = DuplicateResult(root: "/SampleDisk", time: "first", groups: [stable, changed, previouslySkipped],
                                    minSize: 10_000_000, verification: "stable-files-v1")
        store.duplicates = .init(result: first)
        let choices = store.duplicateChoices
        let revision = choices.resultRevision
        let keeper = stable.copies[1].path, leaving = stable.copies[2].path
        choices.keep(keeper, in: stable)
        choices.includeCopy(false, path: leaving, in: stable, revision: revision)
        choices.compare(leaving, in: stable)
        choices.keep(changed.copies[1].path, in: changed)
        choices.include(false, group: previouslySkipped, revision: revision)

        let replacement = stampedGroup("Changed", offset: 11, modified: 2)
        let second = DuplicateResult(root: first.root, time: "second", groups: [replacement, stable, unedited, previouslySkipped],
                                     minSize: first.minSize, verification: first.verification)
        store.duplicates = .init(result: second)

        XCTAssertGreaterThan(choices.resultRevision, revision)
        XCTAssertEqual(choices.kept, [stable.id: keeper])
        XCTAssertEqual(choices.leftCopies, [stable.id: [leaving]])
        XCTAssertEqual(choices.compared, [stable.id: leaving])
        XCTAssertEqual(choices.skippedGroups, [previouslySkipped.id, replacement.id])
        XCTAssertEqual(choices.changedMatches, [replacement.id])
        let selection = second.removalSelection(keeping: choices.kept,
            including: Set(second.groups.map(\.id)).subtracting(choices.skippedGroups), leaving: choices.leftCopies)
        let reviewed = try XCTUnwrap(selection.copyGroups)
        XCTAssertEqual(reviewed.first(where: { $0.keepPath == keeper })?.targetPaths, [stable.copies[0].path])
        XCTAssertFalse(reviewed.flatMap(\.targetPaths).contains { path in replacement.copies.contains { $0.path == path } })
        choices.include(true, group: replacement, revision: revision)
        XCTAssertTrue(choices.skippedGroups.contains(replacement.id), "The earlier result cannot include a changed match")
        choices.include(true, group: replacement, revision: choices.resultRevision)
        XCTAssertFalse(choices.skippedGroups.contains(replacement.id))
        XCTAssertTrue(choices.changedMatches.isEmpty)
    }

    func testDraftIsNotReusedForAnotherSearchScopeOrAnUnprovenMatch() throws {
        let store = try OverviewFixture.store()
        let match = stampedGroup("Studio", offset: 1)
        let choices = store.duplicateChoices
        let first = DuplicateResult(root: "/SampleDisk", time: "first", groups: [match], minSize: 1_048_576, verification: "stable-files-v1")
        store.duplicates = .init(result: first)
        choices.keep(match.copies[1].path, in: match)
        let unknown = DuplicateGroup(size: match.size, copies: match.copies)
        store.duplicates = .init(result: DuplicateResult(root: first.root, time: "unknown", groups: [unknown],
            minSize: first.minSize, verification: first.verification))
        XCTAssertTrue(choices.kept.isEmpty)
        XCTAssertEqual(choices.changedMatches, [match.id])

        store.duplicates = .init(result: DuplicateResult(root: first.root, time: "reference", groups: [match],
            minSize: first.minSize, verification: first.verification, referencePath: match.copies[1].path))
        XCTAssertTrue(choices.skippedGroups.isEmpty)
        XCTAssertTrue(choices.changedMatches.isEmpty)
    }

    func testRenamedCopyWithEquivalentUnicodeRequiresFreshInclusion() throws {
        let store = try OverviewFixture.store()
        let old = stampedGroup("Caf\u{00e9}", offset: 11)
        let renamed = stampedGroup("Cafe\u{0301}", offset: 11)
        XCTAssertEqual(old.id, renamed.id)
        XCTAssertNotEqual(Array(old.id.utf8), Array(renamed.id.utf8))
        func result(_ group: DuplicateGroup, time: String) -> DuplicateResult {
            .init(root: "/SampleDisk", time: time, groups: [group], verification: "stable-files-v1")
        }
        store.duplicates = .init(result: result(old, time: "saved"))
        let choices = store.duplicateChoices
        choices.keep(old.copies[1].path, in: old)
        store.duplicates = .init(result: result(renamed, time: "saved"))
        XCTAssertTrue(choices.kept.isEmpty)
        XCTAssertEqual(choices.changedMatches, [renamed.id])
        XCTAssertEqual(choices.skippedGroups, [renamed.id])
    }

    private func stampedGroup(_ name: String, offset: UInt64, modified: Int64 = 1, fileExtension: String = "bin") -> DuplicateGroup {
        let size = UInt64(12_000_000)
        let copies = (0..<3).map { index in
            let stamp = DuplicateFileStamp(dev: 7, ino: offset + UInt64(index), size: Int64(size), modified: modified, changed: modified, mode: 0o100600, links: 1)
            return DuplicateCopy(path: "/SampleDisk/\(name)/Copy \(index).\(fileExtension)", mtime: modified, bytes: size, stamp: stamp)
        }
        return DuplicateGroup(size: size, copies: copies, wasted: 2 * size, contentHash: String(repeating: String(offset / 10), count: 64))
    }

    func testResultChangesClearKeepersEvenWhenDuplicatesIsNotMounted() throws {
        let store = try OverviewFixture.store()
        let group = DuplicateGroup(size: 4_000_000, copies: [
            .init(path: "/SampleDisk/Originals/Photo.png"),
            .init(path: "/SampleDisk/Archive/Photo.png")])
        let first = DuplicateResult(root: "/SampleDisk", time: "first", groups: [group])
        store.duplicates = DuplicatesState(result: first)
        store.duplicateChoices.keep(group.copies[1].path, in: group)
        store.duplicateChoices.compared[group.id] = group.copies[0].path
        store.duplicateChoices.comparisonExpanded = true
        let revision = store.duplicateChoices.resultRevision
        store.duplicateChoices.include(false, group: group, revision: revision)
        store.duplicates = DuplicatesState(running: true, result: first)
        XCTAssertEqual(store.duplicateChoices.kept[group.id], group.copies[1].path)
        XCTAssertEqual(store.duplicateChoices.compared[group.id], group.copies[0].path)
        XCTAssertEqual(store.duplicateChoices.skippedGroups, [group.id])

        store.duplicates = DuplicatesState(result: .init(root: first.root, time: "second", groups: [group]))
        XCTAssertTrue(store.duplicateChoices.kept.isEmpty)
        XCTAssertTrue(store.duplicateChoices.compared.isEmpty)
        store.duplicateChoices.include(false, group: group, revision: revision)
        XCTAssertTrue(store.duplicateChoices.skippedGroups.isEmpty)
        XCTAssertTrue(store.duplicateChoices.comparisonExpanded)
        XCTAssertEqual(store.duplicateChoices.selectedGroupID, group.id)
    }

    func testSkippingOneMatchKeepsTheComparisonAndAppliesToTheReviewFooterInBothViews() async throws {
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.supportsVerifiedDuplicateRemoval = true
        let north = DuplicateGroup(size: 4_000_000, copies: [
            .init(path: "/SampleDisk/Delivery/Harbor North.dat", bytes: 4_000_000),
            .init(path: "/SampleDisk/Archive/Harbor North.dat", bytes: 4_000_000)
        ])
        let south = DuplicateGroup(size: 2_000_000, copies: [
            .init(path: "/SampleDisk/Delivery/Harbor South.dat", bytes: 2_000_000),
            .init(path: "/SampleDisk/Archive/Harbor South.dat", bytes: 2_000_000)
        ])
        store.duplicates = .init(result: .init(root: "/SampleDisk", time: "shown", groups: [north, south], verification: "stable-files-v1"))
        let choices = store.duplicateChoices
        choices.compare(north.copies[1].path, in: north)
        let suite = "ebb.duplicate-inclusion." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "duplicates.comparison")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle())
            .defaultAppStorage(defaults), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let viewport = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineScrollView }.first)
        let bounds = viewport.convert(viewport.bounds, to: host)
        let labels = ["Include this match", "Review extras in 1 included match", "1 of 2 included", "1 match will stay in place", "Skipped"]
        XCTAssertNil(choices.selectedGroupID, "The visible default match has yet to be selected explicitly")
        let caption = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
            .first { $0.path == north.copies[1].path })
        XCTAssertFalse(caption.size.isHidden)
        choices.include(false, group: north, revision: choices.resultRevision)
        host.layoutSubtreeIfNeeded()
        let compare = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(compare[label], label) }
        XCTAssertEqual(viewport.convert(viewport.bounds, to: host), bounds)
        XCTAssertTrue(caption.size.isHidden)
        XCTAssertEqual(choices.comparison(in: north)?.path, north.copies[1].path)

        defaults.set(false, forKey: "duplicates.comparison")
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        let groups = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(groups[label], label) }
        let row = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCopyRowCell }
            .first { $0.nameCell.toolTip == north.copies[1].path })
        XCTAssertTrue(row.metadataCell.size.isHidden)
        XCTAssertTrue(row.metadataCell.toolTip?.contains("Match skipped") == true)
        XCTAssertEqual(choices.selectedGroupID, north.id)
        choices.filter = "South"
        host.layoutSubtreeIfNeeded()
        let filtered = try RenderedViewText.frames(in: host, labels: ["Review extras in 1 visible match", "1 match will stay in place"])
        XCTAssertNotNil(filtered["Review extras in 1 visible match"])
        XCTAssertNil(filtered["1 match will stay in place"])
        XCTAssertEqual(choices.skippedGroups, [north.id])
        await store.stop()
    }

    func testFilteredAndSkippedMatchesShowEveryProposedExtraCopyInTheFooter() async throws {
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.supportsVerifiedDuplicateRemoval = true
        let north = DuplicateGroup(size: 4_000_000, copies: [
            .init(path: "/SampleDisk/Originals/Master.dat", bytes: 1_000_000),
            .init(path: "/SampleDisk/Delivery/Harbor North.dat", bytes: 2_000_000),
            .init(path: "/SampleDisk/Archive/Offline.dat", bytes: 3_000_000)
        ])
        let south = DuplicateGroup(size: 3_000_000, copies: [
            .init(path: "/SampleDisk/Delivery/Harbor South.dat", bytes: 3_000_000),
            .init(path: "/SampleDisk/Archive/Previous.dat", bytes: 3_000_000)
        ])
        let west = DuplicateGroup(size: 6_000_000, copies: [
            .init(path: "/SampleDisk/Delivery/Beach.dat", bytes: 6_000_000),
            .init(path: "/SampleDisk/Archive/Sunrise.dat", bytes: 6_000_000)
        ])
        store.duplicates = .init(result: .init(root: "/SampleDisk", time: "shown",
            groups: [north, south, west], verification: "stable-files-v1"))
        let choices = store.duplicateChoices
        choices.filter = "Harbor"
        choices.include(false, group: south, revision: choices.resultRevision)
        choices.focus(north)
        let suite = "ebb.duplicate-scope." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        for scheme in [ColorScheme.light, .dark] {
            defaults.set(true, forKey: "duplicates.comparison")
            let size = CGSize(width: 1000, height: 704)
            let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store)
                .defaultAppStorage(defaults).buttonStyle(EbbButtonStyle())
                .environment(\.colorScheme, scheme).background(EbbTheme.paper), size: size,
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let footer = CGRect(x: 0, y: host.isFlipped ? size.height - 78 : 0, width: size.width, height: 78)
            let review = "Review extras in 1 included match"
            let labels = ["1 of 2 included", "2 extra copies", "1 match skipped",
                          "Every extra copy in included matches", "Estimated extra size", review]
            var buttonStart: CGRect?
            choices.keep(north.copies[0].path, in: north)
            for comparison in [true, false] {
                defaults.set(comparison, forKey: "duplicates.comparison")
                await Task.yield()
                host.layoutSubtreeIfNeeded()
                if comparison, let directory = ProcessInfo.processInfo.environment["EBB_QA_DUPLICATE_SCOPE_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let file = "duplicate-scope-\(scheme == .dark ? "dark" : "light").png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                        to: URL(fileURLWithPath: directory).appendingPathComponent(file))
                }
                let expected = DiskFormat.bytes(comparison ? 5_000_000 : 4_000_000)
                let frames = try RenderedViewText.frames(in: host, labels: labels + [expected], region: footer)
                for label in labels + [expected] { XCTAssertNotNil(frames[label], "\(scheme) \(comparison): \(label)") }
                if let button = frames[review], let estimate = frames["Estimated extra size"], let copies = frames["2 extra copies"] {
                    XCTAssertLessThan(copies.maxX, estimate.minX)
                    XCTAssertLessThan(estimate.maxX, button.minX)
                    if let buttonStart {
                        // Compare OCR centers on the rendered pixel grid.
                        let scale = window.backingScaleFactor
                        XCTAssertEqual((button.midX * scale).rounded(), (buttonStart.midX * scale).rounded(), accuracy: scale)
                        XCTAssertEqual((button.midY * scale).rounded(), (buttonStart.midY * scale).rounded(), accuracy: scale)
                    } else { buttonStart = button }
                }
                choices.keep(north.copies[1].path, in: north)
            }
        }
        XCTAssertEqual(choices.skippedGroups, [south.id])
        await store.stop()
    }

    func testCompletedRefreshRetainsNativeMatchingListAndItsReadingPosition() async throws {
        let store = try OverviewFixture.store(); store.section = .duplicates
        let groups = (0..<40).map { index in
            DuplicateGroup(size: UInt64(4_000_000 + index), copies: [
                .init(path: "/SampleDisk/Originals/Photo-\(index).png"),
                .init(path: "/SampleDisk/Archive/Photo-\(index).png")])
        }
        store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "before", groups: groups, verification: "stable-files-v1"))
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let original = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateMatchScrollView }.first)
        original.contentView.scroll(to: NSPoint(x: 0, y: 800)); original.reflectScrolledClipView(original.contentView)
        host.layoutSubtreeIfNeeded()
        let position = original.contentView.bounds.origin
        XCTAssertGreaterThan(position.y, 500)
        let table = try XCTUnwrap(original.documentView as? NSTableView)
        store.duplicateChoices.kept[groups[0].id] = groups[0].copies[1].path
        host.layoutSubtreeIfNeeded()
        store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "after", groups: groups, verification: "stable-files-v1"))
        host.layoutSubtreeIfNeeded()
        let current = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateMatchScrollView }.first)
        XCTAssertTrue(current === original, "New results must not tear down the entire native workspace")
        XCTAssertTrue(current.documentView === table)
        XCTAssertEqual(current.contentView.bounds.origin.y, position.y, accuracy: 1, "Finishing a search must not send the reader to the first match")
        XCTAssertEqual((current.documentView as? NSTableView)?.numberOfRows, 40)
        XCTAssertTrue(store.duplicateChoices.kept.isEmpty, "Retained presentation does not carry removal choices into a new result")
        await store.stop()
    }
    func testChangingSearchPresentationRetainsTheNativeCopiesViewport() async throws {
        let store = try OverviewFixture.store(); store.section = .duplicates
        let group = DuplicateGroup(size: 4_000_000, copies: [
            .init(path: "/SampleDisk/Originals/Photo.png"),
            .init(path: "/SampleDisk/Archive/Photo.png")])
        store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "broad", groups: [group], verification: "stable-files-v1"))
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let original = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let viewport = try XCTUnwrap(original.enclosingScrollView)
        let originalFrame = viewport.convert(viewport.bounds, to: host)
        for (index, reference) in [true, false, true, false].enumerated() {
            store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "mode-\(index)", groups: [group], verification: "stable-files-v1", referencePath: reference ? group.copies[0].path : nil))
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let current = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            XCTAssertTrue(current === original, "Changing search target must retain the existing copies table")
            XCTAssertTrue(current.enclosingScrollView === viewport)
            XCTAssertEqual(current.numberOfRows, 2)
            let frame = viewport.convert(viewport.bounds, to: host)
            XCTAssertTrue(host.bounds.contains(frame))
            XCTAssertEqual(frame, originalFrame, "Search targets share the same comparison geometry")
            XCTAssertLessThanOrEqual(current.rect(ofColumn: current.numberOfColumns - 1).maxX, current.visibleRect.maxX + 1)
        }
        await store.stop()
    }

    func testReplacingBroadAndReferenceResultsPaintsBothComparisonColumns() async throws {
        for dark in [false, true] {
            for width in [1112.0, 1292.0] {
                let store = try OverviewFixture.store(); store.section = .duplicates
                let photograph = DuplicateGroup(size: 4_000_000, copies: [
                    .init(path: "/SampleDisk/Originals/Photograph.png", bytes: 3_000_000),
                    .init(path: "/SampleDisk/Copies/Photograph.png", bytes: 4_000_000)])
                let document = DuplicateGroup(size: 2_000_000, copies: [
                    .init(path: "/SampleDisk/Originals/Report.pdf", bytes: 1_000_000),
                    .init(path: "/SampleDisk/Copies/Report.pdf", bytes: 2_000_000)])
                store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "initial", groups: [photograph, document], verification: "stable-files-v1"))
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store)
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light)
                    .background(EbbTheme.paper), size: CGSize(width: width, height: 704))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                for (index, reference) in [true, false, true, false].enumerated() {
                    store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "changed-\(index)",
                        groups: reference ? [document] : [photograph, document], verification: "stable-files-v1",
                        referencePath: reference ? document.copies[0].path : nil))
                    await Task.yield()
                    host.layoutSubtreeIfNeeded()
                    let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
                    XCTAssertEqual(captions.count, 2)
                    XCTAssertEqual(Set(captions.map(\.path)), Set((reference ? document : photograph).copies.map(\.path)))
                    let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
                    for row in 0..<2 {
                        let copyRow = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell,
                            "Visible copy row must exist without asking AppKit to create it")
                        for cell in [copyRow.keepCell, copyRow.finderCell] {
                            let button = cell.button
                            XCTAssertGreaterThan(button.bounds.width, 0)
                            XCTAssertGreaterThan(button.bounds.height, 0)
                            XCTAssertTrue(cell.bounds.contains(button.frame))
                            XCTAssertFalse(button.visibleRect.isEmpty, "mode=\(reference) row=\(row) cell=\(cell.frame) button=\(button.frame)")
                            XCTAssertTrue(host.bounds.contains(button.convert(button.bounds, to: host)))
                        }
                    }
                    let labels = ["Kept copy", "Compare with", "Keep this", "To remove",
                                  reference ? "2 MB recoverable" : "4 MB recoverable"]
                    let painted = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels {
                        XCTAssertNotNil(painted[label], "mode=\(reference) pass=\(index) width=\(width) dark=\(dark): \(label)")
                        if let frame = painted[label] { XCTAssertTrue(host.bounds.contains(frame)) }
                    }
                    for caption in captions {
                        XCTAssertTrue(host.bounds.contains(caption.convert(caption.bounds, to: host)))
                        XCTAssertFalse(caption.visibleRect.isEmpty)
                        XCTAssertEqual(caption.size.isHidden, caption.path == (reference ? document : photograph).copies[0].path)
                    }
                }
                await store.stop()
            }
        }
    }

}
