import AppKit
import Combine
import Darwin
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ImageSearchIntegrationTests: XCTestCase {
    private func ownedHelper(probe: String) async throws -> (EbbClient, Status, Health, URL) {
        let env = ProcessInfo.processInfo.environment
        guard env["EBB_IMAGE_UI_PROBE"] == probe else { throw XCTSkip("Run scripts/native-image-ui-smoke.py") }
        guard env["EBB_SANDBOX"] == "1", let home = env["EBB_HOME"], let rawPort = env["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else {
            throw NSError(domain: "Owned sandbox required", code: 1)
        }
        let root = URL(fileURLWithPath: home).resolvingSymlinksInPath(), fixture = URL(fileURLWithPath: home).resolvingSymlinksInPath().deletingLastPathComponent()
        guard fixture.deletingLastPathComponent().path == URL(fileURLWithPath: "/private/tmp").resolvingSymlinksInPath().path, fixture.lastPathComponent.hasPrefix("ebb-native-image-ui-"), root.lastPathComponent == "home" else {
            throw NSError(domain: "Refusing non-owned fixture", code: 1)
        }
        let token = try String(contentsOf: root.appendingPathComponent(".local/state/ebb/ui-token"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/api/v1")), token: token)
        let status: Status = try await client.get("/status"), health: Health = try await client.get("/health")
        guard status.sandboxed, URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == root, status.last == nil, !status.scan.running else {
            throw NSError(domain: "Refusing live/scanned helper", code: 1)
        }
        return (client, status, health, root)
    }

    func testNativeImageWorkspaceAndGuardedPreviewsAgainstOwnedHelper() async throws {
        let (client, status, health, root) = try await ownedHelper(probe: "1")
        let folder = root.appendingPathComponent("Pictures/Coastal journey")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var originals: [String: Data] = [:]
        var dimensions: [String: String] = [:]
        for (index, size) in [(1536, 1152), (1024, 768), (960, 720)].enumerated() {
            let image = try ImageSearchLayoutFixture.image(index, width: size.0, height: size.1)
            let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            let path = folder.appendingPathComponent(index == 0 ? "Reference.png" : "Edit \(index).png")
            try bytes.write(to: path); originals[path.path] = bytes
            dimensions[path.path] = "\(size.0) × \(size.1)"
        }
        let store = EbbStore()
        store.connection = .ready(client); store.status = status; store.engineCapabilities = Set(health.capabilities ?? [])
        store.section = .duplicates; store.duplicateMode = .images
        let referencePath = folder.appendingPathComponent("Reference.png").path
        store.imageChoices.folder = folder.path; store.imageChoices.reference = referencePath
        addTeardownBlock { await store.stop() }
        let finished = expectation(description: "Visual search settled")
        let observer = store.imageSearch.$phase.sink {
            switch $0 { case .ready: finished.fulfill(); case .failed(_, let message): XCTFail(message); finished.fulfill(); default: break }
        }
        store.findSimilarImages(in: folder.path, referencePath: referencePath)
        await fulfillment(of: [finished], timeout: 30); observer.cancel()
        let result = try XCTUnwrap(store.imageSearch.phase.displayed)
        XCTAssertEqual(result.comparison.ranked.count, 2)
        let comparison = try XCTUnwrap(result.comparison.ranked.first?.candidate)
        async let first = store.imageSearch.loadPreview(result.comparison.reference, resultID: result.id)
        async let second = store.imageSearch.loadPreview(comparison, resultID: result.id)
        let pair = try await (first, second)
        XCTAssertGreaterThan(pair.0.image.width, 0); XCTAssertGreaterThan(pair.1.image.width, 0)
        XCTAssertLessThan(pair.0.image.width, 1536)
        XCTAssertEqual(pair.0.detail, dimensions[referencePath])
        XCTAssertEqual(pair.1.detail, dimensions[comparison.path])
        let wipeRequest = PhotoWipeRequest(resultID: result.id, reference: result.comparison.reference, candidate: comparison)
        let wipe = try await store.imageSearch.loadPhotoPair(wipeRequest)
        XCTAssertEqual(wipe.count, 2)
        XCTAssertEqual(wipe.map(\.detail), [try XCTUnwrap(dimensions[referencePath]), try XCTUnwrap(dimensions[comparison.path])])
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle())
            .background(EbbTheme.paper), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let deadline = Date().addingTimeInterval(5)
        while AppLibraryFixture.views(host).compactMap({ $0 as? DuplicateImageInspectionView }).count != 2, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000); host.layoutSubtreeIfNeeded()
        }
        XCTAssertEqual(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }.count, 2)
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: root.appendingPathComponent("comparison.png"))
        for (path, bytes) in originals { XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), bytes) }
        let foreign = DuplicatePreviewRequest(path: root.appendingPathComponent("foreign.png").path, logicalBytes: comparison.logicalBytes, modified: comparison.modified, resultTime: comparison.resultTime, stamp: comparison.stamp)
        do { _ = try await store.imageSearch.loadPreview(foreign, resultID: result.id); XCTFail("Unowned preview admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        try Data("owned changed file".utf8).write(to: URL(fileURLWithPath: comparison.path), options: .atomic)
        do { _ = try await store.imageSearch.loadPhotoPair(wipeRequest); XCTFail("Photo pair with a changed candidate admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .changed) }
        do { _ = try await store.imageSearch.loadPreview(comparison, resultID: result.id); XCTFail("Changed preview admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .changed) }
        await store.imageSearch.cancel().value
        do { _ = try await store.imageSearch.loadPhotoPair(wipeRequest); XCTFail("Retired photo pair admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        do { _ = try await store.imageSearch.loadPreview(result.comparison.reference, resultID: result.id); XCTFail("Retired preview admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        XCTAssertNil(store.reviewPlan); XCTAssertNil(store.status?.last)
        print("ok    native visual workspace, paired guarded previews, changed/unowned/retired rejection")
    }

    func testNativePDFWorkspaceAndOrderedPageComparisonAgainstOwnedHelper() async throws {
        let (client, status, health, root) = try await ownedHelper(probe: "pdf")
        let folder = root.appendingPathComponent("Documents/Coastal Field Reports")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var originals: [URL: Data] = [:]
        func write(_ name: String, pages: [Int], password: String? = nil) throws -> URL {
            let file = folder.appendingPathComponent(name)
            let bytes = try pdf(pages: pages, title: name, password: password)
            try bytes.write(to: file)
            originals[file] = bytes
            return file
        }
        let reference = try write("Reference.pdf", pages: [0, 1])
        let samePages = try write("Archive Edition.PDF", pages: [0, 1])
        let newBackPage = try write("Revised Field Report.pdf", pages: [0, 2])
        let reversed = try write("Reordered Pages.pdf", pages: [1, 0])
        let singleRevision = try write("Z - Single Page Revision.pdf", pages: [0, 0])
        let onePage = try write("Cover Only.pdf", pages: [0])
        let longer = try write("Full Field Journal.pdf", pages: Array(repeating: 1, count: 13))
        let encrypted = try write("Locked Report.pdf", pages: [0, 1], password: "fixture")
        for index in 0..<32 { _ = try write("Field Report \(index.formatted(.number.precision(.integerLength(2)))).pdf", pages: [0, index % 2 == 0 ? 2 : 1]) }
        let alias = folder.appendingPathComponent("Link.pdf")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: reference)
        let broken = folder.appendingPathComponent("Broken Report.pdf")
        try Data("Not a PDF".utf8).write(to: broken)
        let ignored = folder.appendingPathComponent("field-notes.txt")
        try Data("Notes".utf8).write(to: ignored)
        XCTAssertNotEqual(originals[reference], originals[samePages], "Different PDF bytes must compare as visual copies only")

        let store = EbbStore()
        store.connection = .ready(client); store.status = status; store.engineCapabilities = Set(health.capabilities ?? [])
        store.section = .duplicates; store.duplicateMode = .pdfs
        XCTAssertTrue(store.supportsVisualSearch(.pdf))
        store.pdfChoices.folder = folder.path; store.pdfChoices.reference = reference.path
        addTeardownBlock { await store.stop() }
        let finished = expectation(description: "PDF search settled")
        let observer = store.pdfSearch.$phase.sink {
            switch $0 { case .ready: finished.fulfill(); case .failed(_, let message): XCTFail(message); finished.fulfill(); default: break }
        }
        let start = DispatchTime.now()
        store.findSimilarVisuals(in: folder.path, referencePath: reference.path, kind: .pdf)
        await fulfillment(of: [finished], timeout: 30); observer.cancel()
        let milliseconds = (DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
        let result = try XCTUnwrap(store.pdfSearch.phase.displayed)
        XCTAssertNil(store.imageSearch.phase.displayed)
        XCTAssertEqual(result.comparison.pdfPageCount, 2)
        XCTAssertEqual(result.comparison.ranked.count, 36)
        let byPath = Dictionary(uniqueKeysWithValues: result.comparison.ranked.map { ($0.candidate.path, $0) })
        let unchanged = try XCTUnwrap(byPath[samePages.path])
        let changed = try XCTUnwrap(byPath[newBackPage.path])
        XCTAssertEqual(unchanged.distance, 0)
        XCTAssertNil(unchanged.largestDifferencePage)
        XCTAssertEqual(unchanged.pdfPageDifferences?.scores, [0, 0])
        XCTAssertGreaterThan(changed.distance, 0)
        XCTAssertEqual(changed.largestDifferencePage, 2)
        XCTAssertEqual(changed.pdfPageDifferences?.scores, [0, changed.distance])
        let reordered = try XCTUnwrap(byPath[reversed.path]?.pdfPageDifferences)
        XCTAssertTrue(reordered.scores.count == 2 && reordered.scores.allSatisfy { $0 > 0 })
        let revised = try XCTUnwrap(byPath[singleRevision.path])
        XCTAssertEqual(revised.distance, reordered.scores.max())
        XCTAssertEqual(revised.pdfPageDifferences?.scores, [0, revised.distance])
        let paths = result.comparison.ranked.map(\.candidate.path)
        XCTAssertLessThan(try XCTUnwrap(paths.firstIndex(of: singleRevision.path)),
                          try XCTUnwrap(paths.firstIndex(of: reversed.path)),
                          "Equally different worst pages should favor the document with an unchanged page")
        let skips = Dictionary(uniqueKeysWithValues: result.comparison.skipped.map { ($0.candidate.path, $0.reason) })
        guard case .differentPDFPageCount? = skips[onePage.path], case .tooManyPDFPages? = skips[longer.path],
              case .unsupportedPDF? = skips[encrypted.path], case .unsupportedPDF? = skips[broken.path] else {
            XCTFail("Expected explicit PDF skip reasons, got \(skips)"); return
        }
        XCTAssertNil(byPath[alias.path]); XCTAssertNil(byPath[ignored.path])
        if ProcessInfo.processInfo.environment["EBB_MEASURE_PDF_REUSE"] == "1" {
            try await measureCandidateSwitches(store.pdfSearch, result: result,
                                               candidates: [unchanged.candidate, changed.candidate])
        }
        let workspace = DuplicatesView(store: store).buttonStyle(EbbButtonStyle())
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, .light)
        let (host, window) = AppLibraryFixture.mount(workspace, size: CGSize(width: 900, height: 704), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        store.pdfChoices.selectedPath = changed.candidate.path
        let deadline = Date().addingTimeInterval(5)
        while AppLibraryFixture.views(host).compactMap({ $0 as? DuplicateImageInspectionView }).count != 2, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000); host.layoutSubtreeIfNeeded()
        }
        let initialViews = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
            .sorted { $0.convert($0.bounds, to: host).minX < $1.convert($1.bounds, to: host).minX }
        let frames = initialViews.map { $0.convert($0.bounds, to: host) }
        XCTAssertEqual(frames.count, 2)
        XCTAssertTrue(frames.allSatisfy { $0.height > 180 && host.bounds.insetBy(dx: -1, dy: -1).contains($0) })
        let labels = ["Page 1 of 2", "Page changes", "Taller means more change"]
        let pageLabels = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(pageLabels[label], label) }
        let initialImages = initialViews.compactMap { $0.scroll.previewImage.image }
        XCTAssertEqual(initialImages.count, 2)
        let candidateTable = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        store.pdfChoices.selectPDFPage(2, in: result)
        host.layoutSubtreeIfNeeded()
        let pendingBitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: pendingBitmap)
        try XCTUnwrap(pendingBitmap.representation(using: .png, properties: [:]))
            .write(to: root.appendingPathComponent("pending-page.png"))
        let pending = try RenderedViewText.frames(in: host, labels: ["Page 1 of 2"])
        XCTAssertNotNil(pending["Page 1 of 2"])
        let stripHeading = try XCTUnwrap(pageLabels["Page changes"])
        let statusRegion = CGRect(x: stripHeading.minX - 4, y: stripHeading.midY - 26, width: 140, height: 52)
        let statusDuringPageChange = try RenderedViewText.frames(in: host, labels: ["Opening page 2"], region: statusRegion)
        XCTAssertNotNil(statusDuringPageChange["Opening page 2"])
        XCTAssertTrue(initialViews.allSatisfy { view in initialImages.contains { view.scroll.previewImage.image === $0 } })
        let pageDeadline = Date().addingTimeInterval(5)
        var refreshedViews: [DuplicateImageInspectionView] = []
        repeat {
            try await Task.sleep(for: .milliseconds(10))
            host.layoutSubtreeIfNeeded()
            refreshedViews = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
                .sorted { $0.convert($0.bounds, to: host).minX < $1.convert($1.bounds, to: host).minX }
            if refreshedViews.count == 2 && zip(refreshedViews, initialImages).allSatisfy({ $0.0.scroll.previewImage.image !== $0.1 }) { break }
        } while Date() < pageDeadline
        XCTAssertEqual(refreshedViews.map { $0.convert($0.bounds, to: host) }, frames)
        XCTAssertTrue(zip(refreshedViews, initialImages).allSatisfy { $0.0.scroll.previewImage.image !== $0.1 })
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Page 2 of 2"])["Page 2 of 2"])
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: root.appendingPathComponent("comparison.png"))

        let sameReference = try XCTUnwrap(refreshedViews.first)
        let retainedImage = try XCTUnwrap(sameReference.scroll.previewImage.image)
        store.pdfChoices.selectedPath = unchanged.candidate.path
        host.layoutSubtreeIfNeeded()
        let switching = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
        let switchBitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: switchBitmap)
        try XCTUnwrap(switchBitmap.representation(using: .png, properties: [:]))
            .write(to: root.appendingPathComponent("candidate-switch.png"))
        XCTAssertEqual(switching.count, 1, "Only the unchanged reference should be visible while the candidate loads")
        XCTAssertTrue(switching.first === sameReference, "Changing candidates must not unmount the reference")
        XCTAssertTrue(switching.first?.scroll.previewImage.image === retainedImage)
        let switchDeadline = Date().addingTimeInterval(5)
        var newPair: [DuplicateImageInspectionView] = []
        repeat {
            try await Task.sleep(for: .milliseconds(10))
            host.layoutSubtreeIfNeeded()
            newPair = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
                .sorted { $0.convert($0.bounds, to: host).minX < $1.convert($1.bounds, to: host).minX }
        } while newPair.count != 2 && Date() < switchDeadline
        XCTAssertEqual(newPair.map { $0.convert($0.bounds, to: host) }, frames)
        XCTAssertTrue(newPair.first === sameReference)
        XCTAssertTrue(newPair.first?.scroll.previewImage.image === retainedImage)
        let earlierPage = PDFComparisonPreviewRequest(resultID: result.id,
            reference: result.comparison.reference.selectingPage(2), candidate: unchanged.candidate.selectingPage(2))
        let earlierReference = try await store.pdfSearch.loadPDFPages(earlierPage)[0].image

        let refreshed = expectation(description: "PDF catalog recheck finished")
        let refreshObserver = store.pdfSearch.$phase.sink {
            switch $0 {
            case .ready(let new) where new.id != result.id: refreshed.fulfill()
            case .failed(_, let message): XCTFail(message); refreshed.fulfill()
            default: break
            }
        }
        store.findSimilarVisuals(in: folder.path, referencePath: reference.path, kind: .pdf)
        await fulfillment(of: [refreshed], timeout: 30)
        refreshObserver.cancel()
        let latest = try XCTUnwrap(store.pdfSearch.phase.displayed)
        XCTAssertNotEqual(latest.id, result.id)
        XCTAssertEqual(latest.comparison.reference.stamp, result.comparison.reference.stamp)
        host.layoutSubtreeIfNeeded()
        let currentTable = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        XCTAssertTrue(currentTable === candidateTable)
        XCTAssertEqual(store.pdfChoices.selectedPath, unchanged.candidate.path)
        let updatedLabels = try RenderedViewText.frames(in: host, labels: ["Page 2 of 2"])
        XCTAssertNotNil(updatedLabels["Page 2 of 2"])

        let currentCandidate = try XCTUnwrap(latest.comparison.ranked.first { $0.candidate.path == changed.candidate.path })
        let currentArchive = try XCTUnwrap(latest.comparison.ranked.first { $0.candidate.path == unchanged.candidate.path })
        let selectedPage = currentCandidate.candidate.selectingPage(2)
        let preview = try await store.pdfSearch.loadPreview(selectedPage, resultID: latest.id)
        XCTAssertEqual(preview.detail, "Page 2 of 2")
        for candidate in [selectedPage.selectingPage(3), currentCandidate.candidate.selectingPage(0)] {
            do { _ = try await store.pdfSearch.loadPreview(candidate, resultID: latest.id); XCTFail("Out-of-range page admitted") }
            catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        }
        for (url, bytes) in originals { XCTAssertEqual(try Data(contentsOf: url), bytes) }
        let changedPair = PDFComparisonPreviewRequest(resultID: latest.id, reference: latest.comparison.reference.selectingPage(2),
                                                       candidate: selectedPage)
        let archivePair = PDFComparisonPreviewRequest(resultID: latest.id, reference: changedPair.reference,
                                                       candidate: currentArchive.candidate.selectingPage(2))
        let firstPair = try await store.pdfSearch.loadPDFPages(changedPair)
        let samePagePair = try await store.pdfSearch.loadPDFPages(archivePair)
        XCTAssertFalse(firstPair[0].image === earlierReference, "A new catalog needs its own reference image")
        XCTAssertTrue(samePagePair[0].image === firstPair[0].image)
        XCTAssertFalse(samePagePair[1].image === firstPair[1].image)
        let changedPage = PDFComparisonPreviewRequest(resultID: latest.id, reference: archivePair.reference.selectingPage(1),
                                                       candidate: archivePair.candidate?.selectingPage(1))
        let pageOne = try await store.pdfSearch.loadPDFPages(changedPage)
        XCTAssertEqual(pageOne[0].detail, "Page 1 of 2")
        XCTAssertFalse(pageOne[0].image === samePagePair[0].image)
        let warmedReference = try await store.pdfSearch.loadPDFPages(archivePair)[0].image
        // Change the candidate without replacing its directory entry. The
        // untouched archive should still pass the catalog's directory check.
        let candidateFile = try FileHandle(forWritingTo: newBackPage)
        try candidateFile.truncate(atOffset: 0)
        try candidateFile.write(contentsOf: Data("owned changed file".utf8))
        try candidateFile.close()
        do { _ = try await store.pdfSearch.loadPDFPages(changedPair); XCTFail("Pair with a changed PDF admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .changed) }
        do { _ = try await store.pdfSearch.loadPreview(selectedPage, resultID: latest.id); XCTFail("Changed PDF admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .changed) }
        let revalidatedReference = try await store.pdfSearch.loadPDFPages(archivePair)[0].image
        XCTAssertFalse(revalidatedReference === warmedReference, "An identity failure must retire the cache")
        let referenceBytes = try XCTUnwrap(originals[reference])
        try Data(repeating: 0x58, count: referenceBytes.count).write(to: reference, options: .atomic)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(archivePair.reference.modified))],
                                              ofItemAtPath: reference.path)
        do { _ = try await store.pdfSearch.loadPDFPages(archivePair); XCTFail("Replaced reference used its cached pixels") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .changed) }
        await store.pdfSearch.cancel().value
        do { _ = try await store.pdfSearch.loadPreview(selectedPage, resultID: latest.id); XCTFail("Retired PDF admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        XCTAssertNil(store.reviewPlan); XCTAssertNil(store.status?.last)
        print("ok    native PDF workspace, ordered pages, skipped files and guarded previews")
        print("PDF fixture: \(result.comparison.ranked.count) ranked · \(result.comparison.skipped.count) skipped · \(milliseconds) ms")
    }

    private func measureCandidateSwitches(_ owner: ImageSearch, result: ImageCatalogComparisonResult,
                                          candidates: [DuplicatePreviewRequest]) async throws {
        let reference = result.comparison.reference.selectingPage(2)
        let pairs = candidates.map { PDFComparisonPreviewRequest(resultID: result.id, reference: reference,
                                                                 candidate: $0.selectingPage(2)) }
        var previous = try await owner.loadPDFPages(pairs[0])[0].image
        let switches = 24
        let cpuBefore = try processCPUTime()
        let started = ProcessInfo.processInfo.systemUptime
        var reused = 0
        for index in 1...switches {
            let previews = try await owner.loadPDFPages(pairs[index % pairs.count])
            XCTAssertEqual(previews.map(\.detail), ["Page 2 of 2", "Page 2 of 2"])
            if previews[0].image === previous { reused += 1 }
            previous = previews[0].image
        }
        let seconds = ProcessInfo.processInfo.systemUptime - started
        let cpuSeconds = try processCPUTime() - cpuBefore
        print("PDF candidate batch: switches=\(switches) reused=\(reused) wallMS=\(seconds * 1000) cpuMS=\(cpuSeconds * 1000) referenceBytes=\(previous.bytesPerRow * previous.height)")
    }

    private func processCPUTime() throws -> Double {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { throw POSIXError(.EIO) }
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }

    private func pdf(pages: [Int], title: String, password: String?) throws -> Data {
        let data = NSMutableData()
        let consumer = try XCTUnwrap(CGDataConsumer(data: data as CFMutableData))
        var box = CGRect(x: 0, y: 0, width: 420, height: 560)
        var options = [kCGPDFContextTitle as String: title]
        if let password {
            options[kCGPDFContextOwnerPassword as String] = "owned-fixture"
            options[kCGPDFContextUserPassword as String] = password
        }
        let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &box, options as CFDictionary))
        for variant in pages {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(red: 0.11, green: 0.3, blue: 0.39, alpha: 1))
            context.fill(CGRect(x: 42, y: 438, width: 336, height: 73))
            let blocks = variant == 0 ? [CGRect(x: 42, y: 96, width: 336, height: 308)] :
                variant == 1 ? [CGRect(x: 42, y: 130, width: 336, height: 166), CGRect(x: 42, y: 312, width: 336, height: 52)] :
                [CGRect(x: 42, y: 96, width: 112, height: 308), CGRect(x: 180, y: 208, width: 198, height: 196)]
            context.setFillColor(CGColor(red: 0.25, green: 0.63, blue: 0.63, alpha: 1))
            context.fill(blocks)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
