import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateMetadataLayoutTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    func testComparisonOffersOnlyUsablePreviewsAndRetainsTheReviewDraft() throws {
        for (name, logicalBytes, peerName) in [("large", 40 * 1_048_576, "Map.pdf"), ("mixed", 4096, "Map.bin")] {
            func copy(_ path: String, inode: UInt64, modified: Int64) -> DuplicateCopy {
                let stamp = DuplicateFileStamp(dev: 1, ino: inode, size: Int64(logicalBytes),
                    modified: modified * 1_000_000_000, changed: modified * 1_000_000_000, mode: 0o600, links: 1)
                return DuplicateCopy(path: path, mtime: modified, bytes: 4096, stamp: stamp)
            }
            let kept = copy("/SampleDisk/Originals/Map.pdf", inode: 2, modified: 1_790_000_000)
            let other = copy("/SampleDisk/Backups/" + peerName, inode: 3, modified: 1_791_000_000)
            let group = DuplicateGroup(size: UInt64(logicalBytes), copies: [kept, other])
            let result = DuplicateResult(root: "/SampleDisk", time: "fixture", groups: [group])
            let choices = DuplicateChoices()
            choices.keep(kept.path, in: group)
            for expanded in [false, true] {
                choices.comparisonExpanded = expanded
                let view = DuplicateComparisonWorkspace(result: result, matches: [group], choices: choices,
                    reveal: { _ in }, canReview: true, supportsCopyReview: true)
                    .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper)
                let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1112, height: 600))
                defer { window.contentView = nil }
                let labels = ["Preview limit", "Load preview", "No preview for this file type", "Remove copy",
                              "Review 1 extra copy", "Search again for previews"]
                let rendered = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
                XCTAssertEqual(rendered["Preview limit"] != nil, name == "large")
                XCTAssertEqual(rendered["Load preview"] != nil, name == "mixed")
                XCTAssertEqual(rendered["No preview for this file type"] != nil, name == "mixed")
                XCTAssertNotNil(rendered["Remove copy"])
                XCTAssertNotNil(rendered["Review 1 extra copy"])
                XCTAssertNil(rendered["Search again for previews"])
                let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
                XCTAssertEqual(Set(captions.map(\.path)), [kept.path, other.path])
                XCTAssertEqual(result.removalSelection(keeping: choices.kept).keepPaths, [kept.path])
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let file = "preview-\(name)-\(expanded ? "expanded" : "standard").png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                        URL(fileURLWithPath: directory).appendingPathComponent(file))
                }
            }
        }
    }

    func testFileDetailsAlignBothRolesAndShowDifferentTimesOnTheSameDay() throws {
        let file = "Studio archive — İstanbul 東京.pdf"
        let kept = DuplicateCopy(path: "/SampleDisk/Final deliverables/2026/Camera library/Approved files/\(file)",
                                 mtime: 1_700_000_000)
        let compared = DuplicateCopy(path: "/SampleDisk/Backup archives/2026/Camera library/Approved files/\(file)",
                                     mtime: kept.mtime + 86)
        func displayedTime(_ copy: DuplicateCopy) -> String {
            DiskFormat.dateWithSeconds(Date(timeIntervalSince1970: Double(copy.mtime)))
        }
        let keptTime = displayedTime(kept), comparedTime = displayedTime(compared)
        XCTAssertEqual(DiskFormat.fileDate(kept.mtime), DiskFormat.fileDate(compared.mtime))
        XCTAssertNotEqual(keptTime, comparedTime)
        for dark in [false, true] {
            let group = DuplicateGroup(size: 4_000_000, copies: [kept, compared])
            let choices = DuplicateChoices()
            choices.keep(kept.path, in: group)
            choices.includeCopy(false, path: compared.path, in: group, revision: choices.resultRevision)
            let selection = DuplicateFileDetailsSheet.Selection(group: group, left: kept, right: compared,
                revision: choices.resultRevision, filter: choices.resultFilter, filterHit: nil)
            let view = DuplicateFileDetailsSheet(selection: selection, choices: choices, canEditDraft: true,
                                                 supportsCopyReview: true, close: { XCTFail("The sheet closed during layout") })
                .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light)
            let size = CGSize(width: 760, height: 446)
            let (host, window) = AppLibraryFixture.mount(view, size: size,
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let left = CGRect(origin: .zero, size: CGSize(width: size.width / 2, height: size.height))
            let right = left.offsetBy(dx: left.width, dy: 0)
            let lhs = try RenderedViewText.frames(in: host, labels: ["Kept copy", keptTime, "Final deliverables", "Copy location"], region: left)
            let rhs = try RenderedViewText.frames(in: host, labels: ["Stays in place", comparedTime, "Backup", "Copy location", "Keep this copy", "Remove this copy"], region: right)
            for label in ["Kept copy", keptTime, "Final deliverables", "Copy location"] {
                XCTAssertTrue(left.contains(try XCTUnwrap(lhs[label], label)))
            }
            for label in ["Stays in place", comparedTime, "Backup", "Copy location", "Keep this copy", "Remove this copy"] {
                XCTAssertTrue(right.contains(try XCTUnwrap(rhs[label], label)))
            }
            XCTAssertEqual(try XCTUnwrap(lhs[keptTime]).midY, try XCTUnwrap(rhs[comparedTime]).midY, accuracy: 3)
            selection.keep(compared, in: choices)
            host.layoutSubtreeIfNeeded()
            let updatedLeft = try RenderedViewText.frames(in: host, labels: [keptTime, "Selected for removal", "Keep this copy"], region: left)
            let updatedRight = try RenderedViewText.frames(in: host, labels: [comparedTime, "Kept copy", "Keep this copy"], region: right)
            for (before, after) in [(lhs[keptTime], updatedLeft[keptTime]), (rhs[comparedTime], updatedRight[comparedTime])] {
                let original = try XCTUnwrap(before)
                let updated = try XCTUnwrap(after)
                // OCR can vary by a few pixels when nearby controls change.
                XCTAssertEqual(original.minX, updated.minX, accuracy: 3)
                XCTAssertEqual(original.midY, updated.midY, accuracy: 3)
            }
            XCTAssertNotNil(updatedLeft["Selected for removal"])
            XCTAssertNotNil(updatedLeft["Keep this copy"])
            XCTAssertNotNil(updatedRight["Kept copy"])
            XCTAssertNil(updatedRight["Keep this copy"])
            if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                    URL(fileURLWithPath: directory).appendingPathComponent("duplicate-file-details-\(dark ? "dark" : "light").png"))
            }
        }
    }

    func testDetailsDraftOnlyAcceptsThePairAndSearchThatOpenedIt() {
        let left = DuplicateCopy(path: "/scan/North/Frame.dat", mtime: 3)
        let right = DuplicateCopy(path: "/scan/South/Frame.dat", mtime: 2)
        let third = DuplicateCopy(path: "/scan/Reserve/Frame.dat", mtime: 1)
        let group = DuplicateGroup(size: 4096, copies: [left, right, third])
        let choices = DuplicateChoices()
        choices.keep(left.path, in: group)
        choices.compare(right.path, in: group)
        let selection = DuplicateFileDetailsSheet.Selection(group: group, left: left, right: right,
            revision: choices.resultRevision, filter: choices.resultFilter, filterHit: nil)
        selection.keep(third, in: choices)
        XCTAssertEqual(choices.kept[group.id], left.path)
        selection.keep(right, in: choices)
        XCTAssertEqual(selection.currentPair(in: choices)?.kept.path, right.path)
        selection.include(left, false, in: choices)
        XCTAssertEqual(choices.leftCopies[group.id], [left.path])
        choices.compare(third.path, in: group)
        selection.keep(left, in: choices)
        selection.include(left, true, in: choices)
        XCTAssertNil(selection.currentPair(in: choices))
        XCTAssertEqual(choices.kept[group.id], right.path)
        XCTAssertEqual(choices.leftCopies[group.id], [left.path])
        choices.compare(left.path, in: group)
        choices.markPreviewChanged(in: group, revision: choices.resultRevision)
        XCTAssertNil(selection.currentPair(in: choices))
    }

    func testCaptionComparesTimesOnlyForVerifiedDatesAndClearsOnReuse() {
        let copy = DuplicateCopy(path: "/SampleDisk/Trip.png", mtime: 1_700_000_000, bytes: 512)
        let caption = DuplicateCaptionView()
        for (other, expected) in [(1_699_999_999, "Newer"), (1_700_000_001, "Older"), (0, ""), (1_700_000_000, "")] {
            caption.configure(copy: copy, root: nil, disposition: .keeper, otherDate: Int64(other))
            XCTAssertEqual(caption.size.stringValue, expected)
            XCTAssertEqual(caption.size.isHidden, expected.isEmpty)
        }
    }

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
                    XCTAssertGreaterThanOrEqual(caption.modified.frame.width, caption.modified.singleLineWidth())
                    XCTAssertEqual(caption.name.frame.width, caption.bounds.width, accuracy: 0.5)
                    XCTAssertEqual(caption.location.lineBreakMode, .byTruncatingHead)
                    XCTAssertEqual(caption.modified.frame.midY, caption.size.frame.midY, accuracy: 0.5)
                    if caption.size.isHidden {
                        XCTAssertEqual(caption.modified.frame.width, caption.bounds.width, accuracy: 0.5)
                    } else {
                        XCTAssertGreaterThanOrEqual(caption.size.frame.width, caption.size.singleLineWidth())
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
        caption.configure(copy: copy, root: "/scan", disposition: .proposed)
        caption.layoutSubtreeIfNeeded()
        XCTAssertGreaterThanOrEqual(caption.size.frame.width, caption.size.singleLineWidth())
        XCTAssertGreaterThanOrEqual(caption.modified.frame.width, caption.modified.singleLineWidth())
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
            caption.configure(copy: copy, root: "/scan", disposition: .proposed, comparedWith: other.path)
            caption.layoutSubtreeIfNeeded()
            XCTAssertEqual(caption.location.stringValue, branch)
            XCTAssertEqual(caption.location.lineBreakMode, .byTruncatingMiddle)
            XCTAssertEqual(caption.toolTip, copy.path)
            XCTAssertEqual(caption.location.toolTip, (copy.path as NSString).deletingLastPathComponent)

            caption.setFrameSize(NSSize(width: 460, height: 58))
            caption.needsLayout = true
            caption.layoutSubtreeIfNeeded()
            XCTAssertEqual(caption.location.stringValue, branch + " › … › Quarterly print and web delivery 2026")

            caption.configure(copy: copy, root: "/scan", disposition: .keeper, comparedWith: "/scan/Archive/Final.dat")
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
