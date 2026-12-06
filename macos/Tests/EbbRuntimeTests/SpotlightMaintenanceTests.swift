import Foundation
import XCTest
@testable import EbbRuntime

final class SpotlightMaintenanceTests: XCTestCase {
    private func fixture(_ body:(URL) async throws -> Void) async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("ebb-spotlight-unit-"+UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}
        try await body(root)
    }
    func testReviewedFolderUsesOneLiteralArgvAndKeepsFilesUnchanged() async throws {
        try await fixture {root in
            let folderURL=root.appendingPathComponent("A+B & notes; 東京",isDirectory:true)
            try FileManager.default.createDirectory(at:folderURL,withIntermediateDirectories:true)
            let file=folderURL.appendingPathComponent("sentinel.txt"),bytes=Data("owned fixture".utf8);try bytes.write(to:file)
            let steps=RecordedMaintenanceSteps(),service=MaintenanceService(environment:[:],execute:{_ = await steps.record($0)})
            let folder=try await service.reviewSpotlightFolder(folderURL)
            XCTAssertEqual(folder.url,folderURL);XCTAssertEqual(folder.name,"A+B & notes; 東京")
            let task=MaintenanceTask.spotlightFolder(folder)
            XCTAssertEqual(task.kind,.spotlightSearch)
            XCTAssertEqual(task.commands.first?.executable,"/usr/bin/mdimport");XCTAssertEqual(task.commands.first?.timeoutSeconds,120)
            try await service.run(task)
            let args=await steps.arguments;XCTAssertEqual(args,[["-i",folderURL.path]])
            XCTAssertEqual(try Data(contentsOf:file),bytes)
        }
    }
    func testOnlyExistingReadableDirectoriesCanBeReviewed() async throws {
        try await fixture {root in
            let file=root.appendingPathComponent("file.txt");try Data().write(to:file)
            let service=MaintenanceService(environment:[:],execute:{_ in XCTFail("Review must not execute")})
            for url in [file,root.appendingPathComponent("missing"),URL(string:"https://example.com/folder")!] {
                do{_ = try await service.reviewSpotlightFolder(url);XCTFail("Invalid folder accepted")}
                catch let error as MaintenanceError{XCTAssertEqual(error,.folderUnavailable)}
            }
        }
    }
    func testReplacedDirectoryIsRejectedBeforeLaunching() async throws {
        try await fixture {root in
            let selected=root.appendingPathComponent("chosen"),kept=root.appendingPathComponent("kept")
            try FileManager.default.createDirectory(at:selected,withIntermediateDirectories:true)
            let steps=RecordedMaintenanceSteps(),service=MaintenanceService(environment:[:],execute:{_ = await steps.record($0)})
            let folder=try await service.reviewSpotlightFolder(selected)
            try FileManager.default.moveItem(at:selected,to:kept);try FileManager.default.createDirectory(at:selected,withIntermediateDirectories:true)
            do{try await service.run(.spotlightFolder(folder));XCTFail("Replacement accepted")}
            catch let error as MaintenanceError{XCTAssertEqual(error,.folderChanged)}
            let before=await steps.arguments;XCTAssertTrue(before.isEmpty)
            let replacement=try await service.reviewSpotlightFolder(selected);try await service.run(.spotlightFolder(replacement))
            let after=await steps.arguments;XCTAssertEqual(after,[["-i",selected.path]])
        }
    }
    func testAliasesResolveOnceAndALaterSymlinkReplacementIsRejected() async throws {
        try await fixture {root in
            let selected=root.appendingPathComponent("chosen"),alias=root.appendingPathComponent("alias"),kept=root.appendingPathComponent("kept")
            try FileManager.default.createDirectory(at:selected,withIntermediateDirectories:true)
            try FileManager.default.createSymbolicLink(at:alias,withDestinationURL:selected)
            let service=MaintenanceService(environment:[:],execute:{_ in XCTFail("Changed path must never launch")})
            let folder=try await service.reviewSpotlightFolder(alias);XCTAssertEqual(folder.url.path,selected.path)
            try FileManager.default.moveItem(at:selected,to:kept);try FileManager.default.createSymbolicLink(at:selected,withDestinationURL:kept)
            do{try await service.run(.spotlightFolder(folder));XCTFail("Symlink replacement accepted")}
            catch let error as MaintenanceError{XCTAssertEqual(error,.folderChanged)}
        }
    }
    func testDemoRefusesEvenAValidReviewedFolder() async throws {
        try await fixture {root in
            let service=MaintenanceService(environment:["EBB_SANDBOX":"1"],execute:{_ in XCTFail("Demo must not launch")})
            let folder=try await service.reviewSpotlightFolder(root)
            do{try await service.run(.spotlightFolder(folder));XCTFail("Demo accepted maintenance")}
            catch let error as MaintenanceError{XCTAssertEqual(error,.demo)}
        }
    }
    func testSpotlightSharesOwnershipAndCancellationWithFinderMaintenance() async throws {
        try await fixture {root in
            let started=expectation(description:"Spotlight request started"),steps=RecordedMaintenanceSteps()
            let service=MaintenanceService(environment:[:],execute:{command in
                let index=await steps.record(command)
                if index==1 {started.fulfill();try await Task.sleep(nanoseconds:10_000_000_000)}
            })
            let folder=try await service.reviewSpotlightFolder(root)
            let work=Task{try await service.run(.spotlightFolder(folder))};await fulfillment(of:[started],timeout:1)
            do{try await service.run(.finderPreviews);XCTFail("Maintenance overlapped")}
            catch let error as MaintenanceError{XCTAssertEqual(error,.busy)}
            work.cancel();do{try await work.value;XCTFail("Cancellation lost")}catch is CancellationError{}
            try await service.run(.finderPreviews)
            let args=await steps.arguments;XCTAssertEqual(args.count,3);XCTAssertEqual(Array(args.suffix(2)),[["-r","cache"],["-r"]])
        }
    }
}
