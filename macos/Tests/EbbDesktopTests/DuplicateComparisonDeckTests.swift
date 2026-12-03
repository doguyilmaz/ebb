import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateComparisonDeckTests: XCTestCase {
    func testLongSavingsEstimateFitsTheHeaderAndKeepsItsFullDescription() {
        let view = DuplicateMatchReadoutView(frame: CGRect(x: 0, y: 0, width: DuplicateMatchReadoutView.width,
                                                            height: DuplicateMatchReadoutView.height))
        view.configure(size: "16.8 MB each", amount: "137.41 GB", zeroSavings: false)
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.estimate.stringValue.contains("137.41 GB"))
        XCTAssertLessThanOrEqual(view.estimate.singleLineWidth(), view.estimate.frame.width)
        XCTAssertEqual(view.estimate.accessibilityLabel(), "Est. 137.41 GB savings")
        XCTAssertTrue(view.toolTip?.contains("Est. 137.41 GB savings") == true)
        view.configure(size: "16.8 MB each", amount: nil, zeroSavings: false)
        XCTAssertTrue(view.estimate.isHidden)
        view.configure(size: "16.8 MB each", amount: "0 B", zeroSavings: true)
        XCTAssertEqual(view.estimate.stringValue, "No estimated savings")
        XCTAssertFalse(view.estimate.isHidden)
    }

    func testEstimateFollowsTheOpenMatchAndDraftWithoutMovingTheCopies() async throws {
        let first = DuplicateGroup(size: 8_000_000, copies: [
            .init(path: "/SampleDisk/Originals/Study.dat", bytes: 8_000_000),
            .init(path: "/SampleDisk/Delivery/Study.dat", bytes: 3_000_000),
            .init(path: "/SampleDisk/Archive/Study.dat", bytes: 0),
            .init(path: "/SampleDisk/Imports/Study.dat", bytes: 1_000_000),
        ])
        let second = DuplicateGroup(size: 16_000_000, copies: [
            .init(path: "/SampleDisk/Originals/Contact sheet.dat", bytes: 16_000_000),
            .init(path: "/SampleDisk/Delivery/Contact sheet.dat", bytes: 12_000_000),
        ])
        for (width, dark, expanded) in [(952.0, false, false), (760.0, true, true)] {
            let choices = DuplicateChoices()
            choices.comparisonExpanded = expanded
            let (host, window) = mount([first, second], choices: choices, width: width, height: 454, dark: dark)
            defer { window.contentView = nil }
            let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            let scroll = try XCTUnwrap(outline.enclosingScrollView)
            let readout = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateMatchReadoutView }.first)
            let initialFrame = scroll.convert(scroll.bounds, to: host)
            let readoutFrame = readout.convert(readout.bounds, to: host)
            let header = CGRect(x: 0, y: host.isFlipped ? 0 : 406, width: width, height: 48)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                    URL(fileURLWithPath: directory).appendingPathComponent("duplicate-estimate-\(dark ? "dark" : "light").png"))
            }

            func check(_ estimate: UInt64?, each: UInt64, action: String) throws {
                host.layoutSubtreeIfNeeded()
                let amount = estimate.map { $0 == 0 ? "No estimated savings" : "Est. \(DiskFormat.bytes($0)) savings" }
                let size = "\(DiskFormat.bytes(each)) each"
                let labels = [size, action] + [amount].compactMap { $0 }
                let frames = try RenderedViewText.frames(in: host, labels: labels, region: header, retryMissing: true)
                let sizeFrame = try XCTUnwrap(frames[size], size)
                let actionFrame = try XCTUnwrap(frames[action], action)
                XCTAssertLessThan(sizeFrame.maxX, actionFrame.minX)
                XCTAssertEqual(readout.fileSize.stringValue, size)
                XCTAssertEqual(readout.estimate.stringValue, amount ?? "")
                XCTAssertEqual(readout.estimate.isHidden, amount == nil)
                XCTAssertEqual(readout.fileSize.alignment, .right)
                XCTAssertEqual(readout.estimate.alignment, .right)
                XCTAssertEqual(readout.fileSize.frame.maxX, readout.estimate.frame.maxX)
                XCTAssertGreaterThanOrEqual(readout.fileSize.frame.width, readout.fileSize.singleLineWidth())
                XCTAssertGreaterThanOrEqual(readout.estimate.frame.width, readout.estimate.singleLineWidth())
                XCTAssertEqual(readout.convert(readout.bounds, to: host), readoutFrame)
                if let amount { XCTAssertLessThan(try XCTUnwrap(frames[amount]).maxX, actionFrame.minX) }
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), initialFrame)
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === outline })
            }

            try check(4_000_000, each: first.size, action: "Review 3 extra copies")
            choices.includeCopy(false, path: first.copies[1].path, in: first, revision: choices.resultRevision)
            await Task.yield()
            try check(1_000_000, each: first.size, action: "Review 2 extra copies")
            choices.keep(first.copies[3].path, in: first)
            await Task.yield()
            try check(8_000_000, each: first.size, action: "Review 2 extra copies")
            choices.includeCopy(false, path: first.copies[0].path, in: first, revision: choices.resultRevision)
            await Task.yield()
            try check(0, each: first.size, action: "Review 1 extra copy")
            choices.include(false, group: first, revision: choices.resultRevision)
            await Task.yield()
            try check(nil, each: first.size, action: "No copies to review")
            choices.focus(second)
            await Task.yield()
            try check(12_000_000, each: second.size, action: "Review 1 extra copy")
        }
    }

    func testCopyScopesChangeTheVisibleRowsWithoutChangingTheReviewOrComparison() async throws {
        let match = group("Camera originals and delivery masters", extension: "dat", count: 32)
        let keeper = match.copies[0].path
        let excluded = match.copies[1].path
        let third = match.copies[2].path
        let all = match.copies.map(\.path)
        for dark in [false, true] {
            let choices = DuplicateChoices()
            choices.focus(match, copy: excluded)
            choices.includeCopy(false, path: excluded, in: match, revision: choices.resultRevision)
            let (host, window) = mount([match], choices: choices, width: 952, height: 454, dark: dark)
            defer { window.contentView = nil }
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let outlineFrame = scroll.convert(scroll.bounds, to: host)
            func changeScope(_ scope: DuplicateCopyListScope) async {
                choices.comparisonCopyScope = scope
                await Task.yield()
                host.layoutSubtreeIfNeeded()
            }
            func paths() -> [String] {
                (0..<table.numberOfRows).compactMap { row in
                    guard let node = table.item(atRow: row) as? DuplicateOutlineNode,
                          case .copy(_, let copy) = node.content else { return nil }
                    return copy.path
                }
            }
            XCTAssertEqual(paths(), all)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: 460))
            scroll.reflectScrolledClipView(scroll.contentView)
            let allPosition = scroll.contentView.bounds.origin.y
            XCTAssertGreaterThan(allPosition, 400)

            await changeScope(.inReview)
            XCTAssertEqual(paths(), Array(all.dropFirst(2)))
            XCTAssertEqual(choices.comparison(in: match)?.path, excluded)
            XCTAssertEqual(table.selectedRow, -1)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), outlineFrame)
            let reviewLabels = ["All 32", "In review 30", "Staying 2", "Review 30 extra copies", "Extra copy 1 of 31", "Locate"]
            let review = try RenderedViewText.frames(in: host, labels: reviewLabels, retryMissing: true)
            for label in reviewLabels { XCTAssertNotNil(review[label], label) }
            try captureScope(host, name: "comparison-review-\(dark ? "dark" : "light")")

            choices.stepComparison(in: match, forward: true, revision: choices.resultRevision)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(choices.comparison(in: match)?.path, third)
            XCTAssertEqual(table.selectedRow, 0, "The selected row uses the displayed scope's index")
            scroll.contentView.scroll(to: NSPoint(x: 0, y: 300))
            scroll.reflectScrolledClipView(scroll.contentView)
            let reviewPosition = scroll.contentView.bounds.origin.y
            XCTAssertGreaterThan(reviewPosition, 250)

            await changeScope(.staying)
            XCTAssertEqual(paths(), [keeper, excluded])
            XCTAssertEqual(choices.comparison(in: match)?.path, third)
            XCTAssertEqual(table.selectedRow, -1)
            XCTAssertEqual(choices.leftCopies[match.id], [excluded])

            await changeScope(.inReview)
            XCTAssertEqual(scroll.contentView.bounds.origin.y, reviewPosition, accuracy: 1)
            choices.includeCopy(false, path: third, in: match, revision: choices.resultRevision)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(paths(), Array(all.dropFirst(3)))
            XCTAssertEqual(table.selectedRow, -1, "A row removed by its checkbox must not select its neighbour")
            XCTAssertEqual(choices.comparison(in: match)?.path, third)
            await changeScope(.staying)
            XCTAssertEqual(paths(), [keeper, excluded, third])
            let scopeLabels = ["All 32", "In review 29", "Staying 3"]
            let scopeCounts = try RenderedViewText.frames(in: host, labels: scopeLabels, retryMissing: true)
            for label in scopeLabels { XCTAssertNotNil(scopeCounts[label], label) }
            try captureScope(host, name: "comparison-staying-\(dark ? "dark" : "light")")

            await changeScope(.all)
            XCTAssertEqual(paths(), all)
            XCTAssertEqual(scroll.contentView.bounds.origin.y, allPosition, accuracy: 1)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), outlineFrame)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })

            choices.include(false, group: match, revision: choices.resultRevision)
            await changeScope(.inReview)
            XCTAssertTrue(paths().isEmpty)
            let empty = try RenderedViewText.frames(in: host, labels: ["No copies in review"])
            XCTAssertNotNil(empty["No copies in review"])
            await changeScope(.staying)
            XCTAssertEqual(paths(), all)
        }
    }

    func testFourFileOnlyRowsFitInTheCompactComparison() async throws {
        let group = group("Session tracking and invoices — İstanbul 東京", extension: "dat")
        let (host, window) = mount([group], choices: DuplicateChoices(), width: 1064, height: 454)
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let fourth = table.rect(ofRow: 3)
        XCTAssertGreaterThan(fourth.height, 0)
        XCTAssertGreaterThanOrEqual(table.visibleRect.maxY, fourth.maxY, "The compact file comparison should make room for four complete copy rows")
    }

    func testLocateFitsInTheCompactToolbarWithThousandsOfCopies() async throws {
        let match = group("Uzun dosya adı — İstanbul 東京", extension: "dat", count: 2_000)
        let compared = match.copies[1_998].path
        let filterHit = DuplicateFilterHit(first: match.copies[1_999].path, second: nil)
        let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-28T12:00:00Z", groups: [match])
        for (width, dark) in [(952.0, false), (852.0, true)] {
            let choices = DuplicateChoices()
            choices.focus(match, copy: compared)
            choices.includeCopy(false, path: compared, in: match, revision: choices.resultRevision)
            choices.comparisonCopyScope = .inReview
            let (host, window) = AppLibraryFixture.mount(
                DuplicateComparisonWorkspace(result: result, matches: [match], choices: choices, reveal: { _ in },
                    filterHits: [match.id: filterHit]), size: CGSize(width: width, height: 454),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            try captureScope(host, name: "comparison-locate-\(dark ? "dark" : "light")")
            let inReview = "In review \(1_998.formatted())"
            let locate = width < 900 ? "Locate copy" : "Locate"
            let counter = "\(1_998.formatted()) / \(1_999.formatted())"
            let names = [inReview, "Staying 2", locate, "Include match", counter]
            let labels = try RenderedViewText.frames(in: host, labels: names)
            let frames = try names.map { try XCTUnwrap(labels[$0], $0) }
            XCTAssertTrue(frames.allSatisfy(host.bounds.contains))
            let toolbarRows = width < 900 ? [Array(frames.prefix(3)), Array(frames.suffix(2))] : [frames]
            for row in toolbarRows {
                for (left, right) in zip(row, row.dropFirst()) {
                    XCTAssertLessThan(left.maxX, right.minX)
                    XCTAssertEqual(left.midY, right.midY, accuracy: 3)
                }
            }
            if width < 900 {
                XCTAssertGreaterThan(abs(frames[2].midY - frames[3].midY), 18)
                let heading = "\(2_000.formatted()) copies"
                let review = "Review \(1_998.formatted()) copies"
                let top = try RenderedViewText.frames(in: host, labels: [heading, review],
                    region: CGRect(x: 300, y: host.isFlipped ? 0 : 410, width: width - 300, height: 44))
                XCTAssertLessThan(try XCTUnwrap(top[heading]).maxX, try XCTUnwrap(top[review]).minX)
            }
        }
    }

    func testExpandedPhotoListKeepsItsNarrowScopeAndTitle() async throws {
        let match = group("Harbor prints", extension: "png", stamped: true)
        let choices = DuplicateChoices()
        choices.comparisonExpanded = true
        choices.comparisonCopyScope = .staying
        let (host, window) = mount([match], choices: choices, width: 760, height: 454, dark: true)
        defer { window.contentView = nil }
        let disclosure = try RenderedViewText.frames(in: host, labels: ["Show copies", "Show all copies"])
        XCTAssertNotNil(disclosure["Show copies"])
        XCTAssertNil(disclosure["Show all copies"])

        choices.showingExpandedCopies = true
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        let names = ["Back to previews", "Include match in review", "Extra copy 1 of 11"]
        let scopes = ["All 12", "In review 11", "Staying 1"]
        let labels = try RenderedViewText.frames(in: host, labels: names + scopes, retryMissing: true)
        let frames = try names.map { try XCTUnwrap(labels[$0], $0) }
        for index in 1..<frames.count {
            XCTAssertLessThan(frames[index - 1].maxX, frames[index].minX)
            XCTAssertEqual(frames[index - 1].midY, frames[index].midY, accuracy: 3)
        }
        let scopeFrames = try scopes.map { try XCTUnwrap(labels[$0], $0) }
        for index in 1..<scopeFrames.count {
            XCTAssertLessThan(scopeFrames[index - 1].maxX, scopeFrames[index].minX)
            XCTAssertEqual(scopeFrames[index - 1].midY, scopeFrames[index].midY, accuracy: 2)
        }
        XCTAssertTrue(host.isFlipped ? scopeFrames[0].midY > frames[0].midY : scopeFrames[0].midY < frames[0].midY)
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        XCTAssertEqual(table.numberOfRows, 1)
        try captureScope(host, name: "comparison-expanded-staying-dark")
    }

    private func captureScope(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let file = URL(fileURLWithPath: directory).appendingPathComponent(name + ".png")
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
    }

    func testEnlargedMatchAndCopyPagersStayDistinctAtNarrowWidth() async throws {
        let file = group("Session tracking and invoices — İstanbul 東京", extension: "dat", count: 12)
        let second = group("Retouched campaign archive — São Paulo", extension: "dat", count: 12)
        for dark in [false, true] {
            let choices = DuplicateChoices()
            choices.comparisonExpanded = true
            let (host, window) = mount([file, second], choices: choices, width: 760, height: 454, dark: dark)
            defer { window.contentView = nil }
            let reviewRegion = CGRect(x: 505, y: host.isFlipped ? 0 : 410, width: 255, height: 44)
            let reviewLabel = "Review 11 extra copies"
            let initial = try RenderedViewText.frames(in: host, labels: ["Match 1 of 2", "Extra copy 1 of 11", "12 identical copies"])
            let match = try XCTUnwrap(initial["Match 1 of 2"])
            let heading = try XCTUnwrap(initial["12 identical copies"])
            let review = try XCTUnwrap(RenderedViewText.frames(in: host, labels: [reviewLabel], region: reviewRegion)[reviewLabel])
            XCTAssertLessThan(heading.maxX, match.minX)
            XCTAssertLessThan(match.maxX, review.minX)
            XCTAssertNotNil(initial["Extra copy 1 of 11"])
            choices.focus(second, copy: second.copies[3].path)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let changed = try RenderedViewText.frames(in: host, labels: ["Match 2 of 2", "Extra copy 3 of 11"])
            XCTAssertEqual(try XCTUnwrap(changed["Match 2 of 2"]).midY, match.midY, accuracy: 1)
            let updatedReview = try XCTUnwrap(RenderedViewText.frames(in: host, labels: [reviewLabel], region: reviewRegion)[reviewLabel])
            XCTAssertEqual(updatedReview.minX, review.minX, accuracy: 1)
            XCTAssertEqual(updatedReview.midY, review.midY, accuracy: 1)
            XCTAssertNotNil(changed["Extra copy 3 of 11"])
            XCTAssertTrue(choices.kept.isEmpty)
        }
    }

    func testCopyNavigationFitsBothLayoutsAndPreservesTheListPosition() async throws {
        let match = group("Session tracking and invoices — İstanbul 東京", extension: "dat")
        for dark in [false, true] {
            let choices = DuplicateChoices()
            let (host, window) = mount([match], choices: choices, width: 1064, height: 454, dark: dark)
            defer { window.contentView = nil }
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: table.rect(ofRow: 2).minY - 10))
            scroll.reflectScrolledClipView(scroll.contentView)
            let readingPosition = scroll.contentView.bounds.origin
            let viewport = scroll.convert(scroll.bounds, to: host)
            XCTAssertGreaterThan(readingPosition.y, 100)
            XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 2)))
            let nextCopy = try XCTUnwrap(table.view(atColumn: 0, row: 2, makeIfNecessary: false) as? DuplicateCopyRowCell)
            XCTAssertTrue(nextCopy.comparisonMarker.isHidden)

            choices.stepComparison(in: match, forward: true, revision: choices.resultRevision)
            XCTAssertFalse(nextCopy.comparisonMarker.isHidden, "The on-screen native row must update with the comparison")
            await Task.yield(); host.layoutSubtreeIfNeeded()
            let label = "Extra copy 2 of 11"
            let compact = try RenderedViewText.frames(in: host, labels: [label, "In review"])
            XCTAssertNotNil(compact[label]); XCTAssertNotNil(compact["In review"])
            XCTAssertEqual(scroll.contentView.bounds.origin, readingPosition)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)

            choices.comparisonExpanded = true
            await Task.yield(); host.layoutSubtreeIfNeeded()
            choices.stepComparison(in: match, forward: true, revision: choices.resultRevision)
            await Task.yield(); host.layoutSubtreeIfNeeded()
            let expanded = "Extra copy 3 of 11"
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: directory).appendingPathComponent("duplicates-expanded-\(dark ? "dark" : "light").png"))
            }
            let frames = try RenderedViewText.frames(in: host, labels: [expanded, "In review", "Review 11 extra copies"])
            XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[expanded])))
            XCTAssertNotNil(frames["Review 11 extra copies"])
            XCTAssertNotNil(frames["In review"])
            let expandedTable = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            XCTAssertTrue(expandedTable === table)
            XCTAssertEqual(expandedTable.numberOfRows, match.copies.count)
            XCTAssertEqual(scroll.contentView.bounds.minY, readingPosition.y)
            XCTAssertGreaterThanOrEqual(expandedTable.visibleRect.height, 3 * DuplicateFilesOutline.comparisonRowHeight)
            XCTAssertEqual(Set(AppLibraryFixture.views(host).compactMap { ($0 as? DuplicateCaptionView)?.path }),
                           Set([match.copies[0].path, match.copies[3].path]))
        }
    }

    func testSwitchingToMediaKeepsTheNativeListTopAndRestoresEachMatchPosition() async throws {
        let file = group("Session tracking and invoices — İstanbul 東京", extension: "dat")
        let media = group("Travel photos from København", extension: "png", stamped: true)
        let choices = DuplicateChoices()
        let (host, window) = mount([file, media], choices: choices, width: 1064, height: 454, dark: true)
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let before = scroll.convert(scroll.bounds, to: host)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 240))
        scroll.reflectScrolledClipView(scroll.contentView)
        let filePosition = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(filePosition, 200)
        choices.selectedGroupID = media.id
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        let after = scroll.convert(scroll.bounds, to: host)
        XCTAssertEqual(host.isFlipped ? after.minY : after.maxY, host.isFlipped ? before.minY : before.maxY, accuracy: 1)
        XCTAssertGreaterThan(before.height - after.height, 30, "Media should use the bottom of the inspector")
        XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 120))
        scroll.reflectScrolledClipView(scroll.contentView)
        let mediaPosition = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(mediaPosition, 90)
        choices.selectedGroupID = file.id
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, filePosition, accuracy: 1)
        choices.selectedGroupID = media.id
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, mediaPosition, accuracy: 1)
    }

    func testBothPhotoLocationsStayVisibleInTheCompactComparisonAndAfterSwappingKeeper() async throws {
        let leaf = "/Artwork/Quarterly print and web delivery 2026/Landscape.png"
        let size: UInt64 = 4_000_000
        let copies = ["Approved A", "Approved B"].enumerated().map { index, folder in
            DuplicateCopy(path: "/SampleDisk/" + folder + leaf, mtime: 1_700_000_000, bytes: size,
                stamp: DuplicateFileStamp(dev: 1, ino: UInt64(index + 1), size: Int64(size), modified: 1_700_000_000, changed: 1, mode: 420, links: 1))
        }
        let match = DuplicateGroup(size: size, copies: copies)
        for dark in [false, true] {
            let choices = DuplicateChoices()
            choices.keep(copies[0].path, in: match)
            let (host, window) = mount([match], choices: choices, width: 1064, height: 454, dark: dark)
            defer { window.contentView = nil }
            let detailX: CGFloat = 340
            let middleX: CGFloat = 682
            let labels = ["Kept copy", "Compare with", "Details"]
            let left = try RenderedViewText.frames(in: host, labels: labels, region: CGRect(x: detailX, y: 0, width: middleX - detailX, height: 150))
            let right = try RenderedViewText.frames(in: host, labels: labels, region: CGRect(x: middleX, y: 0, width: 1064 - middleX, height: 150))
            XCTAssertNotNil(left["Details"])
            XCTAssertNotNil(right["Details"])
            XCTAssertNotNil(left["Kept copy"])
            XCTAssertNotNil(right["Compare with"])
            func firstDetailsPixel(_ frame: CGRect) throws -> CGFloat {
                try RenderedViewPixels.firstInkRow(in: host,
                    topRect: CGRect(x: frame.minX, y: 49, width: frame.width, height: 28))
            }
            XCTAssertEqual(try firstDetailsPixel(XCTUnwrap(left["Details"])),
                           try firstDetailsPixel(XCTUnwrap(right["Details"])))

            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            let frame = table.convert(table.visibleRect, to: host)
            choices.keep(copies[1].path, in: match)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
            XCTAssertEqual(Set(captions.map(\.path)), Set(copies.map(\.path)))
            XCTAssertTrue(captions.first { $0.size.isHidden }?.location.stringValue.hasPrefix("Approved B") == true)
            XCTAssertTrue(captions.first { !$0.size.isHidden }?.location.stringValue.hasPrefix("Approved A") == true)
            XCTAssertEqual(table.convert(table.visibleRect, to: host), frame)
        }
    }

    func testNarrowCopyHeaderFitsItsRoleOrReviewControlBesideKeeperAction() throws {
        let match = group("Very long same-named file with a distinguishing extension", extension: "dat", count: 3)
        let result = DuplicateResult(root: "/SampleDisk", time: "fixture", groups: [match], verification: "stable-files-v1")
        let size = CGSize(width: 852, height: 454)
        for dark in [false, true] {
            for supportsCopyReview in [false, true] {
                let choices = DuplicateChoices()
                choices.focus(match, copy: match.copies[1].path)
                let view = DuplicateComparisonWorkspace(result: result, matches: [match], choices: choices,
                    reveal: { _ in }, supportsCopyReview: supportsCopyReview)
                let (host, window) = AppLibraryFixture.mount(view.buttonStyle(EbbButtonStyle())
                    .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: size,
                    appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let heading = CGRect(x: 602, y: host.isFlipped ? 42 : size.height - 78, width: 230, height: 36)
                let firstLabel = supportsCopyReview ? "Review copy" : "Compare with"
                let words = try RenderedViewText.frames(in: host, labels: [firstLabel, "Keep this"], region: heading)
                let role = try XCTUnwrap(words[firstLabel], firstLabel)
                let keep = try XCTUnwrap(words["Keep this"])
                XCTAssertLessThan(role.maxX, keep.minX)
                XCTAssertEqual(role.midY, keep.midY, accuracy: 3)
                XCTAssertGreaterThan(heading.maxX - keep.maxX, 39, "Reserve space for both location controls")
                let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
                XCTAssertEqual(captions.count, 2)
                let bounds = captions.map { $0.convert($0.bounds, to: host) }
                XCTAssertEqual(bounds[0].minY, bounds[1].minY, accuracy: 1)
                XCTAssertEqual(bounds[0].width, bounds[1].width, accuracy: 1)
                let compared = try XCTUnwrap(captions.first { $0.path == match.copies[1].path })
                XCTAssertEqual(compared.size.stringValue, DiskFormat.bytes(match.copies[1].bytes))
                XCTAssertEqual(compared.size.accessibilityLabel(), "Recoverable space")
                if supportsCopyReview, let directory = ProcessInfo.processInfo.environment["EBB_QA_COMPACT_COMPARE_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let name = dark ? "compact-compare-dark.png" : "compact-compare-light.png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
                }
            }
        }
    }

    func testPreviewedCopyHasItsOwnDraftControlWithoutMovingTheOtherActions() async throws {
        let match = group("Session tracking and invoices — İstanbul 東京", extension: "dat", count: 4)
        let keeper = match.copies[0], compared = match.copies[1]
        let result = DuplicateResult(root: "/SampleDisk", time: "fixture", groups: [match], verification: "stable-files-v1")
        for dark in [false, true] {
            for expanded in [false, true] {
                let choices = DuplicateChoices()
                choices.keep(keeper.path, in: match)
                choices.focus(match, copy: compared.path)
                choices.comparisonExpanded = expanded
                let workspace = DuplicateComparisonWorkspace(result: result, matches: [match], choices: choices,
                    reveal: { _ in XCTFail("Changing the draft must not reveal a file") }, canReview: true,
                    supportsCopyReview: true, reviewMatch: { _ in XCTFail("Changing the draft must not open a review") })
                let binding = workspace.reviewBinding(compared.path, in: match, revision: choices.resultRevision)
                let width: CGFloat = expanded ? 760 : 952
                let (host, window) = AppLibraryFixture.mount(workspace.buttonStyle(EbbButtonStyle())
                    .environment(\.colorScheme, dark ? .dark : .light), size: CGSize(width: width, height: 454),
                    appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let labels = ["Review copy", "Keep this", "Details"]
                let comparisonHeading = CGRect(x: (width + (expanded ? 0 : 301)) / 2, y: host.isFlipped ? 49 : 454 - 77,
                                               width: (width - (expanded ? 0 : 301)) / 2, height: 28)
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let name = "duplicate-actions-\(Int(width))-\(dark ? "dark" : "light").png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                        URL(fileURLWithPath: directory).appendingPathComponent(name))
                }
                let before = try RenderedViewText.frames(in: host, labels: labels, region: comparisonHeading)
                let beforeKeep = try XCTUnwrap(before["Keep this"])
                XCTAssertLessThan(try XCTUnwrap(before["Review copy"]).maxX, beforeKeep.minX)
                let trailingActions = CGRect(x: width - 196, y: comparisonHeading.minY, width: 176, height: comparisonHeading.height)
                XCTAssertTrue(trailingActions.contains(beforeKeep))
                XCTAssertTrue(trailingActions.contains(try XCTUnwrap(before["Details"])))
                let actionPixels = try RenderedViewPixels.bytes(in: host, region: trailingActions)
                let caption = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
                    .first { $0.path == compared.path })
                let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineScrollView }.first)
                let frame = outline.convert(outline.bounds, to: host)
                XCTAssertFalse(caption.size.isHidden)
                XCTAssertTrue(binding.wrappedValue)

                binding.wrappedValue = false
                await Task.yield(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(choices.leftCopies[match.id], [compared.path])
                XCTAssertEqual(caption.size.stringValue, "Stays in place")
                XCTAssertFalse(caption.size.isHidden)
                XCTAssertNil(caption.size.toolTip)
                XCTAssertEqual(outline.convert(outline.bounds, to: host), frame)
                let after = try RenderedViewText.frames(in: host, labels: labels, region: comparisonHeading)
                XCTAssertLessThan(try XCTUnwrap(after["Review copy"]).maxX, beforeKeep.minX)
                XCTAssertEqual(try RenderedViewPixels.bytes(in: host, region: trailingActions), actionPixels)
                let disposition = try RenderedViewText.frames(in: host, labels: ["Stays in place"],
                                                              region: caption.convert(caption.bounds, to: host))
                XCTAssertNotNil(disposition["Stays in place"])
                if !expanded, let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                        to: URL(fileURLWithPath: directory).appendingPathComponent("duplicate-draft-\(dark ? "dark" : "light").png"))
                }
                let selection = result.removalSelection(keeping: choices.kept, leaving: choices.leftCopies)
                XCTAssertEqual(selection.copyGroups?.first?.keepPath, keeper.path)
                XCTAssertEqual(selection.copyGroups?.first?.targetPaths, Array(match.copies.dropFirst(2).map(\.path)))

                choices.include(false, group: match, revision: choices.resultRevision)
                binding.wrappedValue = true
                await Task.yield(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(choices.leftCopies[match.id], [compared.path], "An old control cannot change a skipped match")
                XCTAssertTrue(caption.size.isHidden)
                let skipped = try RenderedViewText.frames(in: host, labels: ["Match skipped", "No copies to review"])
                XCTAssertNotNil(skipped["Match skipped"])
                XCTAssertNotNil(skipped["No copies to review"])
                XCTAssertEqual(outline.convert(outline.bounds, to: host), frame)
                let table = try XCTUnwrap(outline.documentView as? NSOutlineView)
                let fade = try XCTUnwrap(outline.bottomFade)
                let lastRow = table.numberOfRows - 1
                XCTAssertEqual(fade.isHidden, table.rect(ofRow: lastRow).maxY - outline.documentVisibleRect.maxY <= 1)
                XCTAssertNil(fade.hitTest(CGPoint(x: fade.bounds.midX, y: fade.bounds.midY)))
                table.scrollRowToVisible(lastRow)
                XCTAssertTrue(fade.isHidden)
                choices.resetResultChoices()
                binding.wrappedValue = false
                XCTAssertTrue(choices.leftCopies.isEmpty, "An old control cannot edit a newer result")
            }
        }
    }

    private func mount(_ groups: [DuplicateGroup], choices: DuplicateChoices, width: CGFloat, height: CGFloat, dark: Bool = false) -> (NSHostingView<some View>, NSWindow) {
        let result = DuplicateResult(root: "/SampleDisk", time: "fixture", groups: groups, verification: "stable-files-v1")
        let view = DuplicateComparisonWorkspace(result: result, matches: groups, choices: choices, reveal: { _ in }, canReview: true)
            .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper)
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: width, height: height))
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.layoutSubtreeIfNeeded()
        return (host, window)
    }

    private func group(_ name: String, extension suffix: String, stamped: Bool = false, count: Int = 12) -> DuplicateGroup {
        let size: UInt64 = 4_000_000
        let modified: Int64 = 1_700_000_000
        return DuplicateGroup(size: size, copies: (0..<count).map { index in
            let stamp = stamped ? DuplicateFileStamp(dev: 1, ino: UInt64(index + 1), size: Int64(size), modified: modified, changed: 1, mode: 420, links: 1) : nil
            return DuplicateCopy(path: "/SampleDisk/Creative projects/Copied media from İstanbul and 東京/Catalog \(index)/\(name).\(suffix)",
                mtime: modified, bytes: index == 0 ? 0 : size, stamp: stamp)
        })
    }
}
