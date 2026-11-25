import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateMetadataLayoutTests: XCTestCase {
    func testOnlyTheExtraCopyPaintsACompleteSavingsLabelInsideItsPane() throws {
        for dark in [false, true] {
            for width in [1112.0, 1292.0] {
                let copies = [
                    DuplicateCopy(path: "/SampleDisk/Creative projects/Travel photographs from İstanbul 東京/Originals/Landscape with a very long descriptive filename.png", mtime: 1_700_000_000, bytes: 1_000_000),
                    DuplicateCopy(path: "/SampleDisk/Creative projects/Travel photographs from İstanbul 東京/Archive/Retained photographs/Landscape with a very long descriptive filename.png", mtime: 1_700_000_000, bytes: 2_000_000)
                ]
                let group = DuplicateGroup(size: 4_000_000, copies: copies)
                let first = DuplicateGroup(size: 8_000_000, copies: [.init(path: "/SampleDisk/A/trip.mov", bytes: 8_000_000), .init(path: "/SampleDisk/B/trip.mov", bytes: 8_000_000)])
                let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-16T12:00:00Z", groups: [first, group])
                let store = try OverviewFixture.store(); store.section = .duplicates; store.duplicates = DuplicatesState(result: result)
                let choices = store.duplicateChoices; choices.kept[group.id] = copies[0].path
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store)
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: CGSize(width: width, height: 704))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); host.layoutSubtreeIfNeeded()
                choices.selectedGroupID = group.id; host.layoutSubtreeIfNeeded()
                let detailWidth = width - 48 - 301, contentWidth = detailWidth - 40
                let rightX = 345 + (contentWidth + 41) / 2
                let regions = [CGRect(x: 345, y: 0, width: (contentWidth-41)/2, height: 704), CGRect(x: rightX, y: 0, width: (contentWidth-41)/2, height: 704)]
                XCTAssertNil(try RenderedViewText.frames(in: host, labels: ["1 MB recoverable"], region: regions[0])["1 MB recoverable"])
                XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["2 MB recoverable"], region: regions[1])["2 MB recoverable"])
                let matching = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) })
                XCTAssertEqual(matching.selectedRow, 1, "Native list highlight must follow the displayed comparison")
                let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
                XCTAssertEqual(captions.count, 2)
                let firstCaption = try XCTUnwrap(captions.first)
                let secondCaption = try XCTUnwrap(captions.last)
                let firstFrame = firstCaption.convert(firstCaption.bounds, to: host)
                let secondFrame = secondCaption.convert(secondCaption.bounds, to: host)
                XCTAssertEqual(firstFrame.midY, secondFrame.midY, accuracy: 1)
                XCTAssertEqual(firstFrame.width, secondFrame.width, accuracy: 1)
                let guide = try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["Search again for previews"])["Search again for previews"])
                XCTAssertTrue(host.isFlipped ? guide.maxY < firstFrame.minY : guide.minY > firstFrame.maxY)
                for caption in captions {
                    XCTAssertEqual(caption.size.isHidden, caption.path == copies[0].path)
                    for field in [caption.name, caption.location, caption.size, caption.modified] {
                        XCTAssertTrue(caption.bounds.contains(field.frame), "Metadata must stay within its own preview")
                    }
                    XCTAssertGreaterThanOrEqual(caption.modified.frame.width, DuplicateCaptionView.textWidth(caption.modified))
                    XCTAssertEqual(caption.name.frame.width, caption.bounds.width, accuracy: 0.5)
                    XCTAssertEqual(caption.location.lineBreakMode, .byTruncatingHead)
                    XCTAssertEqual(caption.modified.frame.midY, caption.size.frame.midY, accuracy: 0.5)
                    if caption.size.isHidden {
                        XCTAssertEqual(caption.modified.frame.width, caption.bounds.width, accuracy: 0.5)
                    } else {
                        XCTAssertGreaterThanOrEqual(caption.size.frame.width, DuplicateCaptionView.textWidth(caption.size))
                        XCTAssertLessThanOrEqual(caption.modified.frame.maxX + 12, caption.size.frame.minX + 0.5)
                    }
                    XCTAssertEqual(caption.toolTip, caption.path)
                }
                XCTAssertEqual(Set(captions.map(\.path)), Set(copies.map(\.path)))
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("metadata-\(Int(width))-\(dark ? "dark" : "light").png"))
                }
            }
        }
    }

    func testNarrowFileIdentityGivesEachVisibleCaptionItsFullTextWidth() {
        let caption = DuplicateCaptionView(frame: NSRect(x: 0, y: 0, width: 190, height: 58))
        let copy = DuplicateCopy(path: "/scan/Copies/Landscape.png", mtime: 1_700_000_000, bytes: 4_000_000)
        caption.configure(copy: copy, root: "/scan", kept: false)
        caption.layoutSubtreeIfNeeded()
        XCTAssertGreaterThanOrEqual(caption.size.frame.width, DuplicateCaptionView.textWidth(caption.size))
        XCTAssertGreaterThanOrEqual(caption.modified.frame.width, DuplicateCaptionView.textWidth(caption.modified))
        XCTAssertEqual(caption.size.frame.maxX, caption.bounds.maxX)
        XCTAssertLessThanOrEqual(caption.modified.frame.maxX + 6, caption.size.frame.minX)
    }
    func testLocationPresentationKeepsFullIdentityAndRejectsSiblingPrefixes() {
        XCTAssertEqual(DiskFormat.parentLocation("/scan/Photos/Originals/a.png", relativeTo: "/scan"), "Photos › Originals")
        XCTAssertEqual(DiskFormat.parentLocation("/scan/Photos/a.png", relativeTo: "/scan/"), "Photos")
        XCTAssertEqual(DiskFormat.parentLocation("/scan/a.png", relativeTo: "/scan"), "scan")
        XCTAssertEqual(DiskFormat.parentLocation("/scanner/Photos/a.png", relativeTo: "/scan"), "/scanner/Photos")
        XCTAssertEqual(DiskFormat.parentLocation("/scan/Photos/a.png", relativeTo: nil), "/scan/Photos")
    }

    func testComparisonKeepsTheDifferingFolderVisibleWhenTheSharedTailDoesNotFit() {
        let suffix = "/Artwork/Quarterly print and web delivery 2026/Final.dat"
        let left = DuplicateCopy(path: "/scan/Approved A" + suffix, bytes: 4_000_000)
        let right = DuplicateCopy(path: "/scan/Approved B" + suffix, bytes: 4_000_000)
        for (copy, other, branch) in [(left, right, "Approved A"), (right, left, "Approved B")] {
            let caption = DuplicateCaptionView(frame: NSRect(x: 0, y: 0, width: 190, height: 58))
            caption.configure(copy: copy, root: "/scan", kept: false, comparedWith: other.path)
            caption.layoutSubtreeIfNeeded()
            XCTAssertEqual(caption.location.stringValue, branch)
            XCTAssertEqual(caption.location.lineBreakMode, .byTruncatingMiddle)
            XCTAssertEqual(caption.toolTip, copy.path)
            XCTAssertEqual(caption.location.toolTip, (copy.path as NSString).deletingLastPathComponent)

            caption.setFrameSize(NSSize(width: 460, height: 58))
            caption.needsLayout = true
            caption.layoutSubtreeIfNeeded()
            XCTAssertEqual(caption.location.stringValue, branch + " › … › Quarterly print and web delivery 2026")

            caption.configure(copy: copy, root: "/scan", kept: true, comparedWith: "/scan/Archive/Final.dat")
            XCTAssertEqual(caption.location.stringValue, branch + " › Artwork › Quarterly print and web delivery 2026")
            XCTAssertEqual(caption.location.lineBreakMode, .byTruncatingHead)
        }
    }

    func testPreviewKeepPinsTheMatchWithoutChangingOtherKeepersOrReviewScope() {
        let choices = DuplicateChoices()
        let a = DuplicateCopy(path: "/scan/Originals/a.png", bytes: 1_000_000)
        let b = DuplicateCopy(path: "/scan/Copies/a.png", bytes: 2_000_000)
        let group = DuplicateGroup(size: 4_000_000, copies: [a, b])
        choices.kept["other"] = "/scan/unrelated.png"
        choices.keep("/scan/not-in-the-match.png", in: group)
        XCTAssertNil(choices.selectedGroupID)
        XCTAssertNil(choices.kept[group.id])
        choices.keep(b.path, in: group)
        XCTAssertEqual(choices.selectedGroupID, group.id)
        XCTAssertEqual(choices.kept[group.id], b.path)
        XCTAssertEqual(choices.kept["other"], "/scan/unrelated.png")
        XCTAssertEqual(choices.comparison(in: group)?.path, a.path)
        let result = DuplicateResult(root: "/scan", time: "shown", groups: [group])
        XCTAssertEqual(result.removalSelection(keeping: choices.kept).keepPaths, [b.path])
    }

}
