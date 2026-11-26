import AppKit
import Vision
import XCTest

@MainActor
enum RenderedViewText {
    static func frames(in view: NSView, labels: [String], region: CGRect? = nil, exact: Bool = false) throws -> [String: CGRect] {
        let bounds = region ?? view.bounds
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: bounds))
        view.cacheDisplay(in: bounds, to: bitmap)
        let image = try XCTUnwrap(bitmap.cgImage)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.01
        try VNImageRequestHandler(cgImage: image).perform([request])
        var frames: [String: CGRect] = [:]
        for observation in request.results ?? [] {
            guard let text = observation.topCandidates(1).first else { continue }
            for label in labels {
                let words = label.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s*")
                let pattern = exact ? "^" + words + "$" : words
                guard let range = text.string.range(of: pattern, options: [.caseInsensitive, .regularExpression]),
                      let rectangle = try text.boundingBox(for: range) else { continue }
                let box = rectangle.boundingBox
                frames[label] = CGRect(x: bounds.minX + box.minX * bounds.width,
                    y: bounds.minY + (view.isFlipped ? 1 - box.maxY : box.minY) * bounds.height,
                    width: box.width * bounds.width, height: box.height * bounds.height)
            }
        }
        return frames
    }
}
