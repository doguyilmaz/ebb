import EbbCore
import Foundation

/// Reads a live catalog through its originating client and checks provenance
/// around every bounded native batch. No paths are accepted from a second owner.
public actor ImageCatalogComparison {
    typealias Analyze = @Sendable (DuplicatePreviewRequest, [DuplicatePreviewRequest], @escaping @Sendable (ImageSimilarityProgress) async -> Void) async throws -> ImageSimilarityReport
    private let analyze: Analyze
    private var running = false

    public init() {
        let analyzer = ImageSimilarityAnalyzer()
        analyze = { try await analyzer.analyze(reference: $0, candidates: $1, progress: $2) }
    }
    init(analyze: @escaping Analyze) { self.analyze = analyze }

    public func compare(state: ImageCatalogState, request: ImageCatalogRequest, referencePath: String,
                        client: any ImageCatalogClient,
                        progress: @escaping @Sendable (ImageCatalogComparisonProgress) async -> Void = { _ in }) async throws -> ImageCatalogComparisonResult {
        try Task.checkCancellation()
        guard !running else { throw ImageCatalogComparisonError.busy }
        let (summary, expires) = try Self.validate(state, request: request)
        let comparesPDFs = request.kind == .pdf
        let batchLimit = comparesPDFs ? PDFSimilarityAnalyzer.maximumBatchCandidates : ImageSimilarityAnalyzer.maximumCandidates
        let byteLimit = comparesPDFs ? PDFSimilarityAnalyzer.maximumBatchBytes : ImageSimilarityAnalyzer.maximumEncodedBytes
        running = true
        defer { running = false }
        var candidates: [ImageCandidate] = [], skipped: [ImageCandidateSkip] = [], paths: Set<String> = []
        var bytes: UInt64 = 0
        let total = max(summary.candidates, summary.skipped)
        await progress(.loading(completed: 0, total: summary.candidates + summary.skipped))
        // Even an empty catalog gets one page so the live owner is checked.
        for offset in stride(from: 0, to: max(1, total), by: 256) {
            try Self.checkLifetime(expires)
            let response: ImageCatalogPage
            do { response = try await client.imageCatalogPage(id: request.id, offset: offset, limit: 256) }
            catch { try Task.checkCancellation(); throw error }
            try Self.checkLifetime(expires)
            let page = response.page
            guard response.id == request.id, response.expires == state.expires, page.summary == summary,
                  page.offset == offset, page.limit == 256,
                  page.candidates.count == min(256, max(0, summary.candidates - offset)),
                  page.skipped.count == min(256, max(0, summary.skipped - offset)) else { throw ImageCatalogComparisonError.invalidCatalog }
            for candidate in page.candidates {
                guard Self.contains(candidate.path, root: request.path), paths.insert(candidate.path).inserted,
                      Self.isPDF(candidate.path) == comparesPDFs,
                      candidate.logicalBytes > 0, candidate.logicalBytes <= DuplicatePreviewReader.maximumBytes else { throw ImageCatalogComparisonError.invalidCatalog }
                bytes += candidate.logicalBytes // bounded by 20,000 * 32 MiB
            }
            for skip in page.skipped {
                guard Self.contains(skip.path, root: request.path), paths.insert(skip.path).inserted,
                      Self.isPDF(skip.path) == comparesPDFs,
                      !skip.reason.isEmpty, skip.reason.utf8.count <= 256 else { throw ImageCatalogComparisonError.invalidCatalog }
            }
            candidates += page.candidates; skipped += page.skipped
            await progress(.loading(completed: candidates.count + skipped.count, total: summary.candidates + summary.skipped))
        }
        guard bytes == summary.encodedBytes else { throw ImageCatalogComparisonError.invalidCatalog }
        guard let reference = candidates.first(where: { $0.path == referencePath }) else { throw ImageCatalogComparisonError.referenceUnavailable }
        let referenceRequest = Self.preview(reference, time: summary.time)
        let others = candidates.filter { $0.path != referencePath }
        let emptyCheckBytes = try JSONEncoder().encode(ImageCatalogCheckRequest(paths: [])).count
        let referencePathBytes = try JSONEncoder().encode(reference.path).count
        var index = 0, completed = 0, revision: Int?, pdfPageCount: Int?
        var ranked: [ImageSimilarityComparison] = [], analysisSkipped: [ImageSimilaritySkip] = []
        var completedBatches: [[ImageCandidate]] = []
        repeat {
            try Self.checkLifetime(expires)
            var batch: [ImageCandidate] = [], batchBytes = reference.logicalBytes
            var requestBytes = emptyCheckBytes + referencePathBytes
            while index < others.count, batch.count < batchLimit {
                let next = others[index]
                let pathBytes = try JSONEncoder().encode(next.path).count + 1 // separating comma
                // The helper's JSON decoder also has a 1-MiB request limit.
                if batchBytes + next.logicalBytes > byteLimit || requestBytes + pathBytes > 1 << 20 { break }
                batch.append(next); batchBytes += next.logicalBytes; requestBytes += pathBytes; index += 1
            }
            let observed = [reference] + batch
            try await Self.check(observed, client: client, state: state, expires: expires)
            let requests = batch.map { Self.preview($0, time: summary.time) }
            let base = completed, count = summary.candidates
            let report: ImageSimilarityReport
            let publish: @Sendable (ImageSimilarityProgress) async -> Void = { update in
                await progress(.comparing(completed: min(count, base + max(1, update.completed)), total: count))
            }
            do {
                if comparesPDFs {
                    report = try await PDFSimilarityAnalyzer.analyze(reference: referenceRequest, candidates: requests, progress: publish)
                } else {
                    report = try await analyze(referenceRequest, requests, publish)
                }
            } catch { try Task.checkCancellation(); throw error }
            try Self.checkLifetime(expires)
            guard report.reference == referenceRequest, revision == nil || revision == report.visionRevision else { throw ImageCatalogComparisonError.invalidCatalog }
            if comparesPDFs {
                guard let pages = report.pdfPageCount, (1...PDFSimilarityAnalyzer.maximumPages).contains(pages),
                      pdfPageCount == nil || pages == pdfPageCount else { throw ImageCatalogComparisonError.invalidCatalog }
                pdfPageCount = pages
            } else if report.pdfPageCount != nil {
                throw ImageCatalogComparisonError.invalidCatalog
            }
            let returned = report.ranked.map(\.candidate) + report.skipped.map(\.candidate)
            guard returned.count == requests.count, Set(returned) == Set(requests),
                  report.ranked.allSatisfy({ item in
                      guard item.distance.isFinite, item.distance >= 0 else { return false }
                      if let pdfPageCount {
                          guard item.distance <= 1 else { return false }
                          return item.largestDifferencePage.map { item.distance > 0 && (1...pdfPageCount).contains($0) } ?? (item.distance == 0)
                      }
                      return item.largestDifferencePage == nil
                  }) else { throw ImageCatalogComparisonError.invalidCatalog }
            try await Self.check(observed, client: client, state: state, expires: expires)
            completedBatches.append(observed)
            revision = report.visionRevision
            ranked += report.ranked; analysisSkipped += report.skipped
            completed += batch.count
        } while index < others.count
        // An early candidate can change while a later batch is decoded. Check
        // the complete admitted set again before publishing a multi-batch run.
        if completedBatches.count > 1 {
            var validated = 1
            await progress(.validating(completed: 0, total: summary.candidates))
            for batch in completedBatches {
                try await Self.check(batch, client: client, state: state, expires: expires)
                validated += batch.count - 1
                await progress(.validating(completed: validated, total: summary.candidates))
            }
        }
        try Self.checkLifetime(expires)
        ranked.sort { $0.distance == $1.distance ? $0.candidate.path < $1.candidate.path : $0.distance < $1.distance }
        try Self.checkLifetime(expires)
        guard let revision else { throw ImageCatalogComparisonError.invalidCatalog }
        return .init(id: request.id, summary: summary, expires: expires, completedAt: Date(), catalogSkipped: skipped,
                     comparison: .init(reference: referenceRequest, visionRevision: revision, ranked: ranked, skipped: analysisSkipped, pdfPageCount: pdfPageCount))
    }

    private static func check(_ candidates: [ImageCandidate], client: any ImageCatalogClient, state: ImageCatalogState, expires: Date) async throws {
        try checkLifetime(expires)
        let check: ImageCatalogCheck
        do { check = try await client.checkImageCatalog(id: state.id, paths: candidates.map(\.path)) }
        catch { try Task.checkCancellation(); throw error }
        try checkLifetime(expires)
        guard check.id == state.id, check.root == state.path, check.expires == state.expires,
              date(check.time) != nil, check.candidates == candidates else { throw ImageCatalogComparisonError.changed }
    }
    private static func preview(_ candidate: ImageCandidate, time: String) -> DuplicatePreviewRequest {
        .init(path: candidate.path, logicalBytes: candidate.logicalBytes, modified: candidate.modified, resultTime: time, stamp: candidate.stamp)
    }
    private static func validate(_ state: ImageCatalogState, request: ImageCatalogRequest) throws -> (ImageCandidateSummary, Date) {
        let limit = request.kind == .pdf ? 512 : 20_000
        guard request.id.utf8.count == 32, request.id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              request.path.hasPrefix("/"), contains(request.path == "/" ? "/probe" : request.path + "/probe", root: request.path),
              state.id == request.id, state.path == request.path, state.kind == request.kind, state.state == "ready",
              let summary = state.summary, summary.root == request.path, date(summary.time) != nil,
              summary.candidates >= 0, summary.skipped >= 0, summary.candidates <= limit,
              summary.skipped <= limit - summary.candidates, summary.problems >= 0,
              let expires = date(state.expires) else { throw ImageCatalogComparisonError.invalidCatalog }
        try checkLifetime(expires)
        return (summary, expires)
    }
    private static func isPDF(_ path: String) -> Bool {
        URL(fileURLWithPath: path).pathExtension.lowercased() == "pdf"
    }
    private static func date(_ text: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
    }
    private static func checkLifetime(_ expires: Date) throws {
        try Task.checkCancellation()
        guard expires > Date() else { throw ImageCatalogComparisonError.expired }
    }
    private static func contains(_ path: String, root: String) -> Bool {
        guard path.utf8.count <= 4096, !path.utf8.contains(0), path.hasPrefix(root == "/" ? "/" : root + "/") else { return false }
        return !path.dropFirst().split(separator: "/", omittingEmptySubsequences: false).contains { $0.isEmpty || $0 == "." || $0 == ".." }
    }
}
