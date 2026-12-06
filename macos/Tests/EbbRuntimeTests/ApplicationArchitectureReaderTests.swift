import Darwin
import EbbCore
import Foundation
import XCTest
@testable import EbbRuntime

final class ApplicationArchitectureReaderTests: XCTestCase {
    func testAuthoredSignedUniversalFixtureWhenProvided() async throws {
        guard let path = ProcessInfo.processInfo.environment["EBB_ARCHITECTURE_FIXTURE"] else { throw XCTSkip("Optional authored signed universal fixture") }
        let base = URL(fileURLWithPath: path), reader = ApplicationArchitectureReader()
        for (name, count) in [("Original.app", 2), ("Candidate-0.app", 1), ("Candidate-1.app", 2), ("Candidate-2.app", 2)] {
            let app = ApplicationMetadata(name: "Owned fixture", bundleId: "test.ebb.owned.universal", version: "1.0.0", path: base.appendingPathComponent(name).path, executable: "Main")
            let report = try await reader.read(app)
            XCTAssertEqual(report.architectures.count, count)
            XCTAssertTrue(report.architectures.contains { $0.name == "arm64" })
        }
    }
    private func root() throws -> URL {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("ebb-architecture-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }
    func testReadsOwnedMainExecutableAndRejectsChangedMetadataAndNonExecutableHeaders() async throws {
        let root = try root(), reader = ApplicationArchitectureReader()
        let app = try MachOFixture.app(root, data: MachOFixture.fat([MachOFixture.thin(), MachOFixture.thin(cpu: 0x0100_0007, subtype: 3)]))
        let original = try Data(contentsOf: URL(fileURLWithPath: app.path).appendingPathComponent("Contents/MacOS/Main"))
        let report = try await reader.read(app)
        XCTAssertEqual(report.architectures.map(\.name), ["arm64", "x86_64"])
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: app.path).appendingPathComponent("Contents/MacOS/Main")), original)
        for candidate in [ApplicationMetadata(name: "Changed", bundleId: "test.other", path: app.path, executable: "Main"), ApplicationMetadata(name: "Changed", bundleId: app.bundleId, version: "2.0.0", path: app.path, executable: "Main"), ApplicationMetadata(name: "Unsafe", bundleId: app.bundleId, path: app.path, executable: "../Main")] {
            do { _ = try await reader.read(candidate); XCTFail("Mismatched or unsafe metadata accepted") } catch {}
        }
        let library = try MachOFixture.app(root, name: "Library.app", data: MachOFixture.thin(fileType: 6))
        do { _ = try await reader.read(library); XCTFail("A library is not a main executable") } catch {}
    }
    func testRejectsSymlinkedAncestorsInfoAndBinaryAndNeverOpensFIFO() async throws {
        let root = try root(), reader = ApplicationArchitectureReader()
        let app = try MachOFixture.app(root)
        let executable = URL(fileURLWithPath: app.path).appendingPathComponent("Contents/MacOS/Main")
        let outside = root.appendingPathComponent("outside"); try MachOFixture.thin().write(to: outside)
        try FileManager.default.removeItem(at: executable)
        try FileManager.default.createSymbolicLink(at: executable, withDestinationURL: outside)
        do { _ = try await reader.read(app); XCTFail("Executable alias accepted") } catch {}
        try FileManager.default.removeItem(at: executable); XCTAssertEqual(mkfifo(executable.path, 0o600), 0)
        do { _ = try await reader.read(app); XCTFail("FIFO accepted") } catch {}
        let alias = root.appendingPathComponent("Alias.app")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: URL(fileURLWithPath: app.path))
        let linked = ApplicationMetadata(name: app.name, bundleId: app.bundleId, path: alias.path, executable: "Main")
        do { _ = try await reader.read(linked); XCTFail("Bundle alias accepted") } catch {}
        let metadata = URL(fileURLWithPath: app.path).appendingPathComponent("Contents/Info.plist")
        try FileManager.default.removeItem(at: metadata); try FileManager.default.createSymbolicLink(at: metadata, withDestinationURL: outside)
        do { _ = try await reader.read(app); XCTFail("Metadata alias accepted") } catch {}
    }
    func testDescriptorChainRejectsRenamedParentsAndChangedLeaves() throws {
        let root = try root(), app = try MachOFixture.app(root)
        let chain = try ArchitecturePath(path: app.path)
        try chain.append("Contents", directory: true); try chain.append("MacOS", directory: true); try chain.append("Main", directory: false)
        try chain.validate()
        let executable = URL(fileURLWithPath: app.path).appendingPathComponent("Contents/MacOS/Main")
        try Data([1, 2, 3]).write(to: executable)
        XCTAssertThrowsError(try chain.validate())
        let directory = try ArchitecturePath(path: app.path)
        try FileManager.default.moveItem(at: URL(fileURLWithPath: app.path), to: root.appendingPathComponent("Moved.app"))
        _ = try MachOFixture.app(root)
        XCTAssertThrowsError(try directory.validate())
    }
    func testDescriptorChainKeepsCheckingDirectoryPermissions() throws {
        let root = try root()
        let app = try MachOFixture.app(root)
        let bundle = URL(fileURLWithPath: app.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: bundle.path)
        let chain = try ArchitecturePath(path: bundle.path)

        try Data().write(to: bundle.appendingPathComponent("unrelated"))
        try chain.validate()

        try FileManager.default.setAttributes([.posixPermissions: 0o750], ofItemAtPath: bundle.path)
        XCTAssertThrowsError(try chain.validate()) { error in
            guard case ApplicationArchitectureError.changed = error else { return XCTFail("Expected a changed directory, got \(error)") }
        }
    }

    func testFailureAndSuccessDrainOwnedDescriptorsAndCancellationDoesNotPublishARead() async throws {
        let root = try root(), app = try MachOFixture.app(root), reader = ApplicationArchitectureReader()
        for _ in 0..<100 {
            XCTAssertThrowsError(try ArchitecturePath(path: root.appendingPathComponent("missing/app.app").path))
            _ = try await reader.read(app)
        }
        for descriptor in 0..<4096 where fcntl(Int32(descriptor), F_GETFD) >= 0 {
            var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            if fcntl(Int32(descriptor), F_GETPATH, &buffer) == 0 {
                let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                XCTAssertFalse(path == root.path || path.hasPrefix(root.path + "/"), "Owned descriptor was retained")
            }
        }
        let task = Task { withUnsafeCurrentTask { $0?.cancel() }; return try await reader.read(app) }
        do { _ = try await task.value; XCTFail("Cancelled read succeeded") } catch is CancellationError {} catch { XCTFail("Expected cancellation") }
    }

    func testReadErrorDoesNotReportAChangedFile() {
        XCTAssertThrowsError(try ArchitecturePath.bytes(-1, offset: 0, count: 1, size: 1)) { error in
            guard case ApplicationArchitectureError.unavailable = error else { return XCTFail("Expected a read error, got \(error)") }
        }
    }
}
