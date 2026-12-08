import CoreGraphics
import Foundation
import Vision

/// One reference against a bounded batch. Discovery/provenance and user presentation
/// belong to the search owner; this actor never enumerates locations or modifies files.
public actor ImageSimilarityAnalyzer {
    public static let maximumCandidates = 512
    public static let maximumEncodedBytes: UInt64 = 512 * 1_048_576
    private let load: @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview
    private var running = false
    private let revision: Int

    public init() {
        let loader = DuplicatePreviewLoader()
        if #available(macOS 14, *) {
            revision = VNGenerateImageFeaturePrintRequestRevision2
            // Use a consistent analysis scale across camera exports and small copies.
            // The higher-resolution images shown in the comparison pane load separately.
            load = { try await loader.loadForImageComparison($0) }
        } else {
            revision = VNGenerateImageFeaturePrintRequestRevision1
            load = { try await loader.load($0) }
        }
    }
    init(load: @escaping @Sendable (DuplicatePreviewRequest) async throws -> DuplicatePreview) {
        self.load = load
        if #available(macOS 14, *) { revision = VNGenerateImageFeaturePrintRequestRevision2 }
        else { revision = VNGenerateImageFeaturePrintRequestRevision1 }
    }

    public func analyze(reference: DuplicatePreviewRequest, candidates: [DuplicatePreviewRequest],
                        progress: @Sendable (ImageSimilarityProgress) async -> Void = { _ in }) async throws -> ImageSimilarityReport {
        try Task.checkCancellation()
        guard !running else { throw ImageSimilarityError.busy }
        guard candidates.count <= Self.maximumCandidates else { throw ImageSimilarityError.batchTooLarge }
        var paths: Set<String> = [], batch: [DuplicatePreviewRequest] = []
        var bytes = reference.logicalBytes
        try Self.checkObservationBounds(reference)
        try Self.admit(reference)
        for candidate in candidates {
            try Self.checkObservationBounds(candidate)
            if candidate.path == reference.path {
                guard candidate == reference else { throw ImageSimilarityError.ambiguousCandidates }
                continue
            }
            guard paths.insert(candidate.path).inserted else { throw ImageSimilarityError.ambiguousCandidates }
            batch.append(candidate)
            // Oversized/unsupported files are reported as skips without reading them.
            if (try? Self.admit(candidate)) != nil {
                let (sum, overflow) = bytes.addingReportingOverflow(candidate.logicalBytes)
                guard !overflow, sum <= Self.maximumEncodedBytes else { throw ImageSimilarityError.batchTooLarge }
                bytes = sum
            }
        }
        running = true
        defer { running = false }
        let total = batch.count + 1
        await progress(.init(completed: 0, total: total))
        try Task.checkCancellation()
        let referencePrint: VNFeaturePrintObservation
        do { referencePrint = try featurePrint(try await load(reference.selectingResolution(.thumbnail))) }
        catch is CancellationError { throw CancellationError() }
        catch { try Task.checkCancellation(); throw Self.failure(error) }
        await progress(.init(completed: 1, total: total))
        var ranked: [ImageSimilarityComparison] = [], skipped: [ImageSimilaritySkip] = []
        for (index, candidate) in batch.enumerated() {
            try Task.checkCancellation()
            do {
                try Self.admit(candidate)
                let observation = try featurePrint(try await load(candidate.selectingResolution(.thumbnail)))
                var distance: Float = 0
                try referencePrint.computeDistance(&distance, to: observation)
                try Task.checkCancellation()
                guard distance.isFinite, distance >= 0 else { throw ImageSimilarityError.analysisFailed }
                ranked.append(.init(candidate: candidate, distance: distance))
            } catch is CancellationError { throw CancellationError() }
            catch { try Task.checkCancellation(); skipped.append(.init(candidate: candidate, reason: Self.failure(error))) }
            await progress(.init(completed: index + 2, total: total))
        }
        try Task.checkCancellation()
        ranked.sort(by: ImageSimilarityComparison.closestFirst)
        return .init(reference: reference, visionRevision: revision, ranked: ranked, skipped: skipped)
    }

    private func featurePrint(_ preview: DuplicatePreview) throws -> VNFeaturePrintObservation {
        try Task.checkCancellation()
        guard preview.imageCount == 1, preview.pageCount == nil else { throw ImageSimilarityError.multipleImages }
        guard preview.image.width > 0, preview.image.height > 0,
              max(preview.image.width, preview.image.height) <= DuplicatePreviewResolution.thumbnail.maximumPixels else { throw ImageSimilarityError.analysisFailed }
        return try autoreleasepool {
            let request = VNGenerateImageFeaturePrintRequest()
            request.revision = revision
            request.imageCropAndScaleOption = .scaleFit
            try VNImageRequestHandler(cgImage: preview.image, options: [:]).perform([request])
            try Task.checkCancellation()
            guard let observation = request.results?.first else { throw ImageSimilarityError.analysisFailed }
            return observation
        }
    }

    private static func checkObservationBounds(_ request: DuplicatePreviewRequest) throws {
        guard request.path.hasPrefix("/"), request.path.utf8.count <= 4096, !request.path.utf8.contains(0),
              request.resultTime.utf8.count <= 256 else { throw ImageSimilarityError.invalidObservation }
    }
    private static func admit(_ request: DuplicatePreviewRequest) throws {
        guard request.supported, request.page == 1, !request.isPDF else { throw ImageSimilarityError.unsupported }
        guard request.logicalBytes > 0, request.logicalBytes <= DuplicatePreviewRequest.maximumBytes else { throw ImageSimilarityError.tooLarge }
        guard request.stamp != nil else { throw ImageSimilarityError.unverified }
    }
    static func failure(_ error: Error) -> ImageSimilarityError {
        if let error = error as? ImageSimilarityError { return error }
        guard let error = error as? DuplicatePreviewError else { return .analysisFailed }
        switch error {
        case .unsupported, .emptyFile, .invalidPage: return .unsupported
        case .tooLarge: return .tooLarge
        case .changed: return .changed
        case .unavailable: return .unavailable
        case .unverified: return .unverified
        }
    }
}
