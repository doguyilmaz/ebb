import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class ImageSearchLayoutTests: XCTestCase {
    func testAnInactiveComparisonCardWaitsBeforeReadingItsPhoto() async throws {
        let (store, client) = try await ImageSearchLayoutFixture.store(count: 6)
        let result = try XCTUnwrap(store.imageSearch.phase.displayed)
        let request = result.comparison.ranked[4].candidate
        func card(active: Bool) -> some View {
            ImageSearchPreviewCard(request: request, role: "Comparison", folder: "Archive",
                cache: store.imageChoices.previews, owner: store.imageSearch, resultID: result.id,
                reveal: { _ in }, showLocation: {}, photoPreviewActive: active)
                .frame(width: 280, height: 380)
        }
        let (host, window) = AppLibraryFixture.mount(card(active: false), size: CGSize(width: 280, height: 380))
        defer { window.contentView = nil }
        for _ in 0..<6 { await Task.yield(); host.layoutSubtreeIfNeeded() }
        let inactiveReads = await client.checkCount()
        XCTAssertEqual(inactiveReads, 0)
        host.rootView = AnyView(card(active: true))
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            if await client.checkCount() > 0 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let activeReads = await client.checkedPaths()
        XCTAssertEqual(activeReads, [[request.path]])
        await store.stop()
    }

    func testSameNamedVisualFilesKeepTheirFolderIdentityWhenOnePreviewIsUnavailable() async throws {
        let request = ImageCatalogRequest(id: "paired-locations", path: ImageSearchLayoutFixture.folder)
        let initial = ImageSearchLayoutFixture.result(request, count: 1)
        let shared = request.path + "/Client Archive for Coastal Documentary/International Production Files/Colour and Mastering Review 2026"
        let suffix = "/Approved Artwork/Quarterly Print and Digital Delivery/Coast Final.png"
        let reference = ImageSearchLayoutFixture.preview(shared + "/Archive North" + suffix, index: 0, time: initial.summary.time)
        let candidate = ImageSearchLayoutFixture.preview(shared + "/Archive South" + suffix, index: 1, time: initial.summary.time)
        let result = ImageCatalogComparisonResult(id: initial.id, summary: initial.summary, expires: initial.expires,
            completedAt: initial.completedAt, catalogSkipped: [], comparison: .init(reference: reference, visionRevision: 2,
                ranked: [.init(candidate: candidate, distance: 0.01)], skipped: []))
        for (dark, scheme) in [(false, ColorScheme.light), (true, ColorScheme.dark)] {
            let choices = ImageSearchChoices()
            choices.previews.insert(try ImageSearchLayoutFixture.image(0), detail: "512 × 384", for: reference)
            let owner = ImageSearch()
            let (host, window) = AppLibraryFixture.mount(
                ImageComparisonWorkspace(result: result, projection: choices.projection(for: result), choices: choices,
                                         owner: owner, reveal: { _ in }).buttonStyle(EbbButtonStyle())
                    .environment(\.colorScheme, scheme).background(EbbTheme.paper),
                size: CGSize(width: 852, height: 470), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let failure = "Search again to preview"
            for _ in 0..<12 { await Task.yield(); host.layoutSubtreeIfNeeded() }
            let labels = ["Archive North", "Archive South", failure]
            let painted = try RenderedViewText.frames(in: host, labels: labels)
            try render(host, "image-comparison-recorded-locations-\(dark)")
            for label in labels { XCTAssertNotNil(painted[label], label) }
            let dimensions = ["512", "384 px"]
            let leftDetails = CGRect(x: 261, y: host.isFlipped ? host.bounds.height - 100 : 0, width: 286, height: 100)
            let rightDetails = leftDetails.offsetBy(dx: 293, dy: 0)
            let referenceSize = try RenderedViewText.frames(in: host, labels: dimensions, region: leftDetails)
            let candidateSize = try RenderedViewText.frames(in: host, labels: dimensions, region: rightDetails)
            XCTAssertEqual(referenceSize.count, dimensions.count, "A loaded preview shows the original pixel dimensions")
            XCTAssertTrue(candidateSize.isEmpty, "An unavailable preview must not borrow dimensions from the other file")
            if let north = painted["Archive North"], let south = painted["Archive South"] {
                XCTAssertLessThan(north.maxX, south.minX)
                // Measure the shared “Archive” glyphs at the leading edge of both caption columns.
                let band = CGRect(x: leftDetails.minX - 2, y: (north.midY + south.midY) / 2 - 9,
                                  width: 36, height: 18)
                let leftInk = try RenderedViewPixels.inkBounds(in: host, region: band)
                let rightInk = try RenderedViewPixels.inkBounds(in: host, region: band.offsetBy(dx: rightDetails.minX - leftDetails.minX, dy: 0))
                XCTAssertEqual(leftInk.minY, rightInk.minY, accuracy: 1)
                XCTAssertEqual(leftInk.maxY, rightInk.maxY, accuracy: 1)
            }
            XCTAssertEqual(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }.count, 1)
            for x in [261.0, 554.0] {
                let header = CGRect(x: x, y: host.isFlipped ? 52 : host.bounds.height - 91, width: 275, height: 39)
                let controls = try RenderedViewText.frames(in: host, labels: ["Location"], region: header)
                XCTAssertNotNil(controls["Location"], "Each preview has its own recorded location")
            }
        }
    }

    func testReusedRankLabelsFitThroughTheCatalogLimit() throws {
        let request = ImageCatalogRequest(id: String(repeating: "a", count: 32), path: ImageSearchLayoutFixture.folder)
        let item = try XCTUnwrap(ImageSearchLayoutFixture.result(request).comparison.ranked.first)
        let cell = ImageCandidateCell(frame: CGRect(x: 0, y: 0, width: 240, height: 72))
        for position in [1, 99, 603, 20000, 2] {
            cell.configure(item, position: position, rankWidth: ImageCandidateCell.rankColumnWidth(for: position))
            cell.layoutSubtreeIfNeeded()
            let label = try XCTUnwrap(AppLibraryFixture.views(cell).compactMap { $0 as? NSTextField }.first { $0.stringValue == String(position) })
            let naturalSize = try XCTUnwrap(label.cell).cellSize(forBounds: CGRect(x: 0, y: 0, width: 1000, height: 100))
            XCTAssertGreaterThanOrEqual(label.bounds.width, naturalSize.width)
            XCTAssertTrue(cell.bounds.contains(label.frame))
        }
    }

    func testSmallCandidateListsGiveNamesSpaceWithoutVaryingTheRankGutterByRow() throws {
        let item = ImageSimilarityComparison(candidate: ImageSearchLayoutFixture.preview(
            "/SampleDisk/Archive Edition.PDF", index: 0, time: "2026-11-17"), distance: 0.01)
        let cell = ImageCandidateCell(frame: CGRect(x: 0, y: 0, width: 186, height: 72))
        let width = ImageCandidateCell.rankColumnWidth(for: 35)
        var previous: CGRect?
        for position in [1, 10, 35] {
            cell.configure(item, position: position, rankWidth: width)
            cell.layoutSubtreeIfNeeded()
            let filename = try XCTUnwrap(AppLibraryFixture.views(cell).compactMap { $0 as? NSTextField }
                .first { $0.stringValue == "Archive Edition.PDF" })
            let rank = try XCTUnwrap(AppLibraryFixture.views(cell).compactMap { $0 as? NSTextField }
                .first { $0.stringValue == String(position) })
            XCTAssertGreaterThanOrEqual(filename.bounds.width, filename.singleLineWidth())
            XCTAssertGreaterThan(filename.frame.minX, rank.frame.maxX)
            if let previous { XCTAssertEqual(previous, filename.frame) }
            previous = filename.frame
        }
    }
    func testEmptyVisualModeFitsWithoutAnOuterScrollAtSupportedWidths() async throws {
        for width in [900.0, 1112.0, 1292.0] {
            for dark in [false, true] {
                let store = EbbStore(); store.duplicateMode = .images; store.section = .duplicates
                store.engineCapabilities = ["image-candidate-catalog-v1"]
                let (host, window) = mount(store, width: width, dark: dark)
                defer { window.contentView = nil }
                let labels = try RenderedViewText.frames(in: host, labels: ["Find another perspective", "Choose a folder", "Choose an image", "Similar images"])
                for label in ["Find another perspective", "Choose a folder", "Choose an image"] { XCTAssertNotNil(labels[label], label) }
                XCTAssertTrue(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.isEmpty)
                try render(host, "images-empty-\(Int(width))-\(dark)")
                await store.stop()
            }
        }
    }
    func testPairedPreviewsStayEqualAndStableAcrossRecheckAndExpansion() async throws {
        for width in [900.0, 1112.0, 1292.0] {
            for dark in [false, true] {
                let (store, client) = try await ImageSearchLayoutFixture.store()
                let (host, window) = mount(store, width: width, dark: dark)
                defer { window.contentView = nil }
                let initial = try previews(host)
                XCTAssertEqual(initial[0].size.width, initial[1].size.width, accuracy: 0.01)
                XCTAssertEqual(initial[0].size.height, initial[1].size.height, accuracy: 0.01)
                XCTAssertGreaterThan(initial[0].height, 180)
                for frame in initial { XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(frame)) }
                try render(host, "images-ready-\(Int(width))-\(dark)")
                await client.holdStart()
                let request = ImageCatalogRequest(id: String(repeating: "f", count: 32), path: ImageSearchLayoutFixture.folder)
                let recheck = store.imageSearch.search(request, referencePath: store.imageChoices.reference!, client: client)
                await client.waitForStarts(2)
                host.layoutSubtreeIfNeeded()
                let checking = try previews(host)
                for index in initial.indices { XCTAssertEqual(checking[index].minY, initial[index].minY, accuracy: 0.01); XCTAssertEqual(checking[index].height, initial[index].height, accuracy: 0.01) }
                await client.releaseStart(); await recheck.value
                store.imageChoices.expanded = true; host.layoutSubtreeIfNeeded()
                let enlarged = try previews(host)
                XCTAssertGreaterThan(enlarged[0].width, initial[0].width + 100)
                XCTAssertTrue(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.isEmpty)
                try render(host, "images-expanded-\(Int(width))-\(dark)")
                store.imageChoices.expanded = false; host.layoutSubtreeIfNeeded()
                XCTAssertEqual(try previews(host)[0].width, initial[0].width, accuracy: 0.01)
                await store.stop()
            }
        }
    }
    func testLargeRankedListVirtualizesAndSelectionPreservesViewport() async throws {
        let (store, _) = try await ImageSearchLayoutFixture.store(count: 2000)
        let (host, window) = mount(store, width: 1112, dark: false)
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        XCTAssertEqual(table.numberOfRows, 2000)
        XCTAssertLessThan(AppLibraryFixture.views(table).compactMap { $0 as? ImageCandidateCell }.count, 30)
        let original = table.enclosingScrollView!.convert(table.enclosingScrollView!.bounds, to: host)
        table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        XCTAssertEqual(store.imageChoices.selectedPath, store.imageSearch.phase.displayed?.comparison.ranked[2].candidate.path)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.enclosingScrollView!.convert(table.enclosingScrollView!.bounds, to: host), original)
        store.imageChoices.filter = "0100"
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual(table.selectedRow, -1)
        let filteredCell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? ImageCandidateCell)
        let labels = AppLibraryFixture.views(filteredCell).compactMap { ($0 as? NSTextField)?.stringValue }
        XCTAssertTrue(labels.contains("100"), "A name filter must preserve the candidate's similarity rank")
        let compared = try XCTUnwrap(store.imageSearch.phase.displayed?.comparison.ranked[99].candidate)
        store.imageChoices.previews.insert(try ImageSearchLayoutFixture.image(1), detail: "512 × 384", for: compared)
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(store.imageChoices.selectedPath, compared.path)
        let selectedRow = try XCTUnwrap(table.rowView(atRow: 0, makeIfNecessary: false))
        for label in AppLibraryFixture.views(filteredCell).compactMap({ $0 as? NSTextField }) {
            XCTAssertLessThanOrEqual(label.convert(label.bounds, to: selectedRow).maxX, selectedRow.bounds.maxX - 7,
                                     "The selected row background must contain its labels")
        }
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Result 1 of 1"])["Result 1 of 1"])
        try render(host, "filtered-rank")
        XCTAssertLessThanOrEqual(store.imageChoices.previews.decodedBytes, 32 * 1_048_576)
        await store.stop()
    }
    func testEnlargedVisualResultsShowPositionAndRestoreAnOffscreenCandidate() async throws {
        let (store, _) = try await ImageSearchLayoutFixture.store(count: 2000)
        let choices = store.imageChoices
        let result = try XCTUnwrap(store.imageSearch.phase.displayed)
        let index = 1489
        choices.selectedPath = result.comparison.ranked[index].candidate.path
        choices.expanded = true
        let (host, window) = mount(store, width: 900, dark: false)
        defer { window.contentView = nil }
        let label = "Candidate \((index + 1).formatted()) of \(result.comparison.ranked.count.formatted())"
        let labels = try RenderedViewText.frames(in: host, labels: [label], retryMissing: true)
        XCTAssertNotNil(labels[label], "The enlarged comparison needs a way to choose another candidate.")
        let projection = choices.projection(for: result)
        choices.stepCandidate(forward: true, in: projection, result: result)
        XCTAssertEqual(choices.selectedPath, result.comparison.ranked[index + 1].candidate.path)
        XCTAssertEqual(choices.projection(for: result).id, projection.id)
        choices.expanded = false
        host.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        XCTAssertEqual(table.selectedRow, index + 1)
        XCTAssertTrue(table.visibleRect.intersects(table.rect(ofRow: index + 1)), "Restoring the list should reveal the chosen candidate.")
        XCTAssertLessThan(AppLibraryFixture.views(table).compactMap { $0 as? ImageCandidateCell }.count, 30)
        await store.stop()
    }

    func testCandidateNavigationStaysWithinTheCurrentFilterAndRetiresOlderActions() {
        let choices = ImageSearchChoices()
        let request = ImageCatalogRequest(id: "images", path: ImageSearchLayoutFixture.folder)
        let result = ImageSearchLayoutFixture.result(request, count: 300)
        let all = choices.projection(for: result)
        choices.selectCandidate(at: 250, in: all)
        let initial = choices.selectedPath
        choices.filter = "edit 000"
        choices.stepCandidate(forward: true, in: all, result: result)
        XCTAssertEqual(choices.selectedPath, initial)

        let filtered = choices.projection(for: result)
        XCTAssertEqual(filtered.rows.count, 9)
        XCTAssertEqual(choices.comparedCandidate(in: result)?.candidate.path, initial)
        XCTAssertNil(initial.flatMap(filtered.index(for:)))
        choices.stepCandidate(forward: false, in: filtered, result: result)
        XCTAssertEqual(choices.selectedPath, initial)
        choices.stepCandidate(forward: true, in: filtered, result: result)
        XCTAssertEqual(choices.selectedPath, initial)
        choices.selectCandidate(at: 0, in: filtered)
        choices.stepCandidate(forward: true, in: filtered, result: result)
        XCTAssertEqual(choices.selectedPath, filtered.rows[1].candidate.path)
        let chosen = choices.selectedPath
        choices.selectCandidate(at: 250, in: all)
        XCTAssertEqual(choices.selectedPath, chosen)
        choices.filter = ""
        XCTAssertEqual(chosen.flatMap(choices.projection(for: result).index(for:)), 1)
    }

    func testPhotoFilterKeepsThePairAndRevealsTheExactCandidateAgain() async throws {
        for dark in [false, true] {
            let (store, _) = try await ImageSearchLayoutFixture.store(count: 300)
            let choices = store.imageChoices
            let result = try XCTUnwrap(store.imageSearch.phase.displayed)
            let index = 149
            let compared = result.comparison.ranked[index].candidate
            choices.selectedPath = compared.path
            choices.previews.insert(try ImageSearchLayoutFixture.image(1), detail: "512 × 384", for: compared)
            store.engineCapabilities.insert("verified-folder-reference-v1")
            let (host, window) = mount(store, width: 900, dark: dark)
            defer { window.contentView = nil }
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
            let before = table.enclosingScrollView!.frame
            let mode = dark ? "dark" : "light"
            try render(host, "visual-unfiltered-\(mode)")
            choices.filter = "edit 000"
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(table.numberOfRows, 9)
            XCTAssertEqual(table.selectedRow, -1)
            XCTAssertEqual(table.enclosingScrollView!.frame, before)
            XCTAssertEqual(store.visualExactSearch()?.candidate, compared)
            let labels = ["edit 0150", "Outside this filter", "Show in results"]
            let filtered = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(filtered[label], label) }
            try render(host, "visual-filtered-\(mode)")

            choices.filter = "nothing matches this query"
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(table.numberOfRows, 0)
            XCTAssertEqual(store.visualExactSearch()?.candidate, compared)
            let empty = try RenderedViewText.frames(in: host, labels: ["edit 0150", "No matches for this filter"])
            XCTAssertNotNil(empty["edit 0150"])
            XCTAssertNotNil(empty["No matches for this filter"])

            choices.filter = "edit 000"
            host.layoutSubtreeIfNeeded()
            let projection = choices.projection(for: result)
            choices.showComparedCandidate(in: projection, result: result)
            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(choices.filter.isEmpty)
            XCTAssertEqual(table.selectedRow, index)
            XCTAssertTrue(table.visibleRect.intersects(table.rect(ofRow: index)))
            XCTAssertEqual(store.visualExactSearch()?.candidate, compared)
            await store.stop()
        }
    }

    func testPDFFilterKeepsTheCandidateAndCurrentPageInTheExpandedView() throws {
        let request = ImageCatalogRequest(id: "pdf-filtered", path: ImageSearchLayoutFixture.folder, kind: .pdf)
        let result = ImageSearchLayoutFixture.result(request, count: 30)
        for scheme in [ColorScheme.light, .dark] {
            let choices = ImageSearchChoices()
            let all = choices.projection(for: result)
            choices.selectCandidate(at: 19, in: all)
            choices.selectPDFPage(7, in: result)
            choices.expanded = true
            choices.filter = "edit 000"
            let projection = choices.projection(for: result)
            let view = ImageComparisonWorkspace(result: result, projection: projection, choices: choices,
                                                owner: ImageSearch(), reveal: { _ in })
                .environment(\.colorScheme, scheme).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 852, height: 470),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["edit 0020", "Show in results", "Page 7 of 12"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
            try render(host, "pdf-filtered-expanded-\(scheme == .dark ? "dark" : "light")")
            choices.showComparedCandidate(in: projection, result: result)
            XCTAssertFalse(choices.expanded)
            XCTAssertTrue(choices.filter.isEmpty)
            XCTAssertEqual(choices.pdfPage(in: result), 7)
            XCTAssertEqual(choices.selectedPath, result.comparison.ranked[19].candidate.path)
        }
    }

    func testPdfCandidateAndPageControlsStayInPlaceWhenTheChangeHintAppears() throws {
        let request = ImageCatalogRequest(id: "pdf", path: ImageSearchLayoutFixture.folder, kind: .pdf)
        let result = ImageSearchLayoutFixture.result(request, count: 2)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let choices = ImageSearchChoices()
            let projection = choices.projection(for: result)
            let (host, window) = AppLibraryFixture.mount(ImageComparisonWorkspace(result: result, projection: projection,
                choices: choices, owner: ImageSearch(), reveal: { _ in }).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper),
                size: CGSize(width: 852, height: 470), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let first = try RenderedViewText.frames(in: host, labels: ["Candidate 1 of 2", "Page 1 of 12", "Page changes", "No measured difference"])
            let stripHeading = try XCTUnwrap(first["Page changes"])
            XCTAssertNotNil(first["No measured difference"])
            let candidateCount = try XCTUnwrap(first["Candidate 1 of 2"])
            // Take only letters from the unchanged prefix. Vision can report
            // different substring boxes for the two complete counter strings.
            let candidatePrefix = CGRect(x: candidateCount.minX, y: candidateCount.minY,
                                         width: candidateCount.width * 0.36, height: candidateCount.height)
                .insetBy(dx: -4, dy: -3)
            let originalCandidate = try RenderedViewPixels.bytes(in: host, region: candidatePrefix)
            let pageRegion = try XCTUnwrap(first["Page 1 of 12"]).insetBy(dx: -3, dy: -3)
            let originalPage = try RenderedViewPixels.bytes(in: host, region: pageRegion)
            choices.stepCandidate(forward: true, in: projection, result: result)
            host.layoutSubtreeIfNeeded()
            let next = try RenderedViewText.frames(in: host, labels: ["Candidate 2 of 2", "Page 1 of 12", "Page changes", "Taller means more change"])
            let candidate = try XCTUnwrap(next["Candidate 2 of 2"])
            let page = try XCTUnwrap(next["Page 1 of 12"])
            XCTAssertLessThan(candidate.maxX, page.minX)
            XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: candidatePrefix) == originalCandidate,
                          "The candidate label must stay in place when its ordinal changes")
            XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: pageRegion) == originalPage,
                          "The page readout must not move when the largest-change shortcut appears")
            let changedHeading = try XCTUnwrap(next["Page changes"])
            XCTAssertEqual(changedHeading.midY, stripHeading.midY, accuracy: 1)
            XCTAssertNotNil(next["Taller means more change"])
            // Test ink in each cell's number area. Vision groups nearby digits
            // into one observation and sometimes omits an isolated digit.
            let strip = CGRect(x: 415, y: stripHeading.midY - 8, width: 398, height: 16)
            let pitch = (strip.width + 3) / 12
            for index in 0..<12 {
                let label = CGRect(x: strip.minX + CGFloat(index) * pitch + 5, y: strip.minY,
                                   width: pitch - 13, height: strip.height)
                let ink = try RenderedViewPixels.inkBounds(in: host, region: label)
                XCTAssertGreaterThan(ink.height, 4, "Page \(index + 1) needs visible text")
                XCTAssertTrue(label.contains(ink), "Page \(index + 1) fits inside its cell")
            }
            XCTAssertTrue(host.bounds.contains(page))
            try render(host, "pdf-page-changes-\(appearance == .darkAqua ? "dark" : "light")")
        }
    }
    func testPdfRecheckRetainsTheCandidateTableAndReadingPosition() async throws {
        let client = ImageSearchFixtureClient()
        let owner = ImageSearch(compare: { _, request, _, _, _ in
            let replaced = request.id.hasPrefix("f")
            return await ImageSearchLayoutFixture.result(request, count: 80, pdfPages: replaced ? 2 : 12,
                                                         referenceVersion: replaced ? 1000 : 0)
        })
        let store = EbbStore(imageSearch: owner)
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:1/api/v1")), token: "render-fixture"))
        store.engineCapabilities = ["pdf-candidate-catalog-v1"]
        let choices = store.pdfChoices
        let folder = ImageSearchLayoutFixture.folder
        let initial = ImageCatalogRequest(id: String(repeating: "d", count: 32), path: folder, kind: .pdf)
        let fixture = ImageSearchLayoutFixture.result(initial, count: 80)
        let reference = fixture.comparison.reference.path
        choices.folder = folder; choices.reference = reference
        choices.selectedPath = fixture.comparison.ranked[24].candidate.path
        await owner.search(initial, referencePath: reference, client: client).value
        XCTAssertEqual(owner.phase.displayed?.id, initial.id)

        let size = CGSize(width: 900, height: 590)
        let (host, window) = AppLibraryFixture.mount(SimilarImagesView(store: store, choices: choices, owner: owner, kind: .pdf)
            .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: size)
        defer { window.contentView = nil }
        let original = try XCTUnwrap(owner.phase.displayed)
        choices.selectPDFPage(7, in: original)
        host.layoutSubtreeIfNeeded()
        let before = try RenderedViewText.frames(in: host, labels: ["Page 7 of 12"])
        let pageRegion = try XCTUnwrap(before["Page 7 of 12"]).insetBy(dx: -5, dy: -3)
        let originalPage = try RenderedViewPixels.bytes(in: host, region: pageRegion)
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: table.rect(ofRow: 22).minY + 7))
        scroll.reflectScrolledClipView(scroll.contentView)
        let viewport = scroll.convert(scroll.bounds, to: host)
        let offset = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(offset, 1400)

        choices.folder = "/Another location/International Coastal Documentary — Preliminary Proofs 2026"
        choices.reference = choices.folder.map { $0 + "/Approved for distribution — master colour proof revised.pdf" }
        host.layoutSubtreeIfNeeded()
        let earlier = "Earlier"
        let changedOptions = try RenderedViewText.frames(in: host, labels: [earlier, "Compare PDFs"])
        for label in [earlier, "Compare PDFs"] { XCTAssertNotNil(changedOptions[label], label) }
        XCTAssertEqual(choices.pdfPage(in: original), 7)
        XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: pageRegion) == originalPage,
                      "Changing options must keep the displayed page readout in place")
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
        XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 1)
        XCTAssertTrue(owner.canLoadPreviews(for: original.id))
        choices.folder = folder; choices.reference = reference

        await client.holdStart()
        let next = ImageCatalogRequest(id: String(repeating: "e", count: 32), path: folder, kind: .pdf)
        let checking = owner.search(next, referencePath: reference, client: client)
        await client.waitForStarts(2)
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(owner.canLoadPreviews(for: original.id))
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
        XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 1)
        let pending = try RenderedViewText.frames(in: host, labels: ["Page 7 of 12"])
        XCTAssertNotNil(pending["Page 7 of 12"])
        await client.releaseStart(); await checking.value
        XCTAssertEqual(owner.phase.displayed?.id, next.id)
        await Task.yield(); host.layoutSubtreeIfNeeded()

        let current = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let currentScroll = try XCTUnwrap(current.enclosingScrollView)
        XCTAssertTrue(current === table, "Finishing a recheck should retain the native results table.")
        XCTAssertTrue(currentScroll === scroll, "The viewport should stay mounted through a catalog refresh.")
        XCTAssertEqual(currentScroll.convert(currentScroll.bounds, to: host), viewport)
        XCTAssertEqual(currentScroll.contentView.bounds.minY, offset, accuracy: 1)
        XCTAssertEqual(current.selectedRow, 24)
        XCTAssertTrue(owner.canLoadPreviews(for: next.id))
        let refreshed = try XCTUnwrap(owner.phase.displayed)
        let after = try RenderedViewText.frames(in: host, labels: ["Page 7 of 12"])
        XCTAssertNotNil(after["Page 7 of 12"])
        choices.selectPDFPage(10, in: original)
        choices.selectPDFPage(13, in: refreshed)
        XCTAssertEqual(choices.pdfPage(in: refreshed), 7)

        let replaced = ImageCatalogRequest(id: String(repeating: "f", count: 32), path: folder, kind: .pdf)
        await owner.search(replaced, referencePath: reference, client: client).value
        await Task.yield(); host.layoutSubtreeIfNeeded()
        let latest = try XCTUnwrap(owner.phase.displayed)
        XCTAssertNotEqual(latest.comparison.reference.stamp, original.comparison.reference.stamp)
        let replacement = try RenderedViewText.frames(in: host, labels: ["Page 1 of 2", "Page 7 of 12"])
        XCTAssertNotNil(replacement["Page 1 of 2"])
        XCTAssertNil(replacement["Page 7 of 12"])
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 1)
        await store.stop()
    }

    private func previews(_ host: NSView) throws -> [CGRect] {
        let views = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
        XCTAssertEqual(views.count, 2)
        guard views.count == 2 else { throw NSError(domain: "Missing paired previews", code: 1) }
        return views.map { $0.convert($0.bounds, to: host) }.sorted { $0.minX < $1.minX }
    }
    private func mount(_ store: EbbStore, width: Double, dark: Bool) -> (NSHostingView<AnyView>, NSWindow) {
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: CGSize(width: width, height: 704))
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.layoutSubtreeIfNeeded(); return (host, window)
    }
    private func render(_ host: NSView, _ name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_IMAGE_UI_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
