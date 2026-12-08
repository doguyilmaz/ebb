import EbbCore
import Foundation
@testable import EbbRuntime

actor ImageCatalogFixtureClient: ImageCatalogClient {
    enum Fault: CaseIterable { case none, pageID, pageOffset, truncated, repeated, outside, checkID, checkChanged }
    nonisolated let request: ImageCatalogRequest
    nonisolated let ready: ImageCatalogState
    nonisolated let candidates: [ImageCandidate]
    private(set) var offsets: [Int] = []
    private(set) var checks: [[String]] = []
    private var fault: Fault = .none
    private var faultAtCheck = 1
    private var throwsCheck = false
    private var changedPath: String?
    private var holdNumber: Int?
    private var onHold: (@Sendable () -> Void)?
    private var held: CheckedContinuation<Void, Never>?
    private let skips: [ImageCandidateSkip]

    init(count: Int = 3, bytes: UInt64 = 1024, skip: Bool = false, folder: String = "/selected", expires: Date = Date().addingTimeInterval(300)) {
        let request = ImageCatalogRequest(id: String(repeating: "a", count: 32), path: folder)
        self.request = request
        candidates = (0..<count).map { index in
            .init(path: request.path + String(format: "/%05d.png", index), logicalBytes: bytes, modified: 1,
                  stamp: .init(dev: 1, ino: UInt64(index + 1), size: Int64(bytes), modified: 1, changed: 1, mode: 0o100600, links: 1))
        }
        skips = skip ? [.init(path: request.path + "/empty.png", reason: "empty")] : []
        let time = Date().ISO8601Format()
        let summary = ImageCandidateSummary(root: request.path, time: time, candidates: count, skipped: skips.count, encodedBytes: UInt64(count) * bytes,
                                            observedFiles: UInt64(count + skips.count), nonImageFiles: 0, incompleteDirectories: 0, problems: 0, elapsed: 1)
        ready = .init(id: request.id, path: request.path, state: "ready", created: time, expires: expires.ISO8601Format(.init(includingFractionalSeconds: true)), summary: summary)
    }
    func setFault(_ value: Fault, atCheck: Int = 1) { fault = value; faultAtCheck = atCheck }
    func holdCheck(_ number: Int, onHold: @escaping @Sendable () -> Void) { holdNumber = number; self.onHold = onHold }
    func release() { held?.resume(); held = nil }
    func failChecks(_ value: Bool) { throwsCheck = value }
    func change(_ path: String) { changedPath = path }
    func startImageCatalog(_ request: ImageCatalogRequest) async throws -> ImageCatalogState { ready }
    func imageCatalog(id: String) async throws -> ImageCatalogState { ready }
    func cancelImageCatalog(id: String) async throws -> ImageCatalogState { .init(id: id, path: request.path, state: "cancelled", created: ready.created, expires: ready.expires) }
    func imageCatalogPage(id: String, offset: Int, limit: Int) async throws -> ImageCatalogPage {
        offsets.append(offset)
        var page = Array(candidates[min(offset, candidates.count)..<min(offset + limit, candidates.count)])
        if fault == .truncated, !page.isEmpty { page.removeLast() }
        if fault == .repeated, page.count > 1 { page[1] = page[0] }
        if fault == .outside, let first = page.first {
            page[0] = .init(path: "/outside/file.png", logicalBytes: first.logicalBytes, modified: first.modified, stamp: first.stamp)
        }
        return .init(id: fault == .pageID ? "foreign" : id, expires: ready.expires,
                     page: .init(offset: fault == .pageOffset ? offset + 1 : offset, limit: limit, summary: ready.summary!, candidates: page,
                                 skipped: Array(skips[min(offset, skips.count)..<min(offset + limit, skips.count)])))
    }
    func checkImageCatalog(id: String, paths: [String]) async throws -> ImageCatalogCheck {
        checks.append(paths)
        let number = checks.count
        if holdNumber == number {
            await withCheckedContinuation { held = $0; onHold?() }
        }
        if throwsCheck { throw URLError(.networkConnectionLost) }
        var values = paths.compactMap { path in candidates.first { $0.path == path } }
        if let index = values.firstIndex(where: { $0.path == changedPath }) {
            let old = values[index]
            values[index] = .init(path: old.path, logicalBytes: old.logicalBytes + 1, modified: old.modified, stamp: old.stamp)
        }
        if fault == .checkChanged, number == faultAtCheck, let first = values.first {
            values[0] = .init(path: first.path, logicalBytes: first.logicalBytes + 1, modified: first.modified, stamp: first.stamp)
        }
        return .init(id: fault == .checkID && number == faultAtCheck ? "foreign" : id, root: request.path, time: ready.created, expires: ready.expires, candidates: values)
    }
}
