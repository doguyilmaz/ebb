import AppKit
import Vision
import XCTest

@MainActor
enum RenderedViewText {
    static func frames(in view: NSView, labels: [String], region: CGRect? = nil, exact: Bool = false, retryMissing: Bool = false) throws -> [String: CGRect] {
        let bounds = region ?? view.bounds
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: bounds))
        view.cacheDisplay(in: bounds, to: bitmap)
        var background = CGColor(gray: 1, alpha: 1)
        view.effectiveAppearance.performAsCurrentDrawingAppearance { background = NSColor.windowBackgroundColor.cgColor }
        let image = try flatten(XCTUnwrap(bitmap.cgImage), scale: 1, background: background)
        var result = try recognize(image, labels: labels, bounds: bounds, flipped: view.isFlipped, exact: exact)
        if retryMissing {
            // Vision sometimes merges adjacent glyphs at a particular raster scale. Keep exact
            // labels and normalized coordinates, and reuse the same captured pixels for retries.
            for scale in [0.8, 1.4] {
                let missing = labels.filter { result[$0] == nil }
                guard !missing.isEmpty else { break }
                let recovered = try recognize(flatten(image, scale: scale, background: background), labels: missing,
                                              bounds: bounds, flipped: view.isFlipped, exact: exact)
                result.merge(recovered) { original, _ in original }
            }
        }
        return result
    }

    private static func flatten(_ image: CGImage, scale: Double, background: CGColor) throws -> CGImage {
        let width = max(1, Int(Double(image.width) * scale))
        let height = max(1, Int(Double(image.height) * scale))
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(background)
        context.fill(rect)
        context.interpolationQuality = .high
        context.draw(image, in: rect)
        return try XCTUnwrap(context.makeImage())
    }

    private static func recognize(_ image: CGImage, labels: [String], bounds: CGRect, flipped: Bool, exact: Bool) throws -> [String: CGRect] {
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
                let words = label.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s*")
                let pattern = exact ? "^" + words + "$" : words
                guard let range = text.string.range(of: pattern, options: [.caseInsensitive, .regularExpression]),
                      let rectangle = try text.boundingBox(for: range) else { continue }
                let box = rectangle.boundingBox
                frames[label] = CGRect(x: bounds.minX + box.minX * bounds.width,
                    y: bounds.minY + (flipped ? 1 - box.maxY : box.minY) * bounds.height,
                    width: box.width * bounds.width, height: box.height * bounds.height)
            }
        }
        if let directory = ProcessInfo.processInfo.environment["EBB_OCR_DUMP_DIR"], labels.contains(where: { frames[$0] == nil }) {
            let name = UUID().uuidString
            let url = URL(fileURLWithPath: directory)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? png.write(to: url.appendingPathComponent(name + ".png"))
            }
            let read = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            let missing = "missing=" + labels.filter { frames[$0] == nil }.joined(separator: " | ")
            try? ([missing] + read).joined(separator: "\n").write(to: url.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
        }
        return frames
    }
}
