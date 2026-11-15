import AppKit
import Vision
import XCTest

@MainActor
enum RenderedViewText {
    static func frames(in view: NSView, labels: [String]) throws -> [String: CGRect] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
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
                let pattern = label.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s*")
                guard let range = text.string.range(of: pattern, options: [.caseInsensitive, .regularExpression]),
                      let rectangle = try text.boundingBox(for: range) else { continue }
                let box = rectangle.boundingBox
                frames[label] = CGRect(x: box.minX * view.bounds.width,
                    y: (view.isFlipped ? 1 - box.maxY : box.minY) * view.bounds.height,
                    width: box.width * view.bounds.width, height: box.height * view.bounds.height)
            }
        }
        return frames
    }
}
