import ScreenCaptureKit

final class WindowFrames: NSObject, SCStreamOutput, @unchecked Sendable {
    struct CapturedFrame: Encodable {
        let displayOffsetMS: Double
        let deliveryDelayMS: Double
        let contentRect: [Double]?
        let screenRect: [Double]?
    }

    struct WorkspacePixelChanges: Encodable {
        struct Change: Encodable {
            let inputOffsetMS: Double
            let largestRGBDelta: Int
            let pixelsAbove24: Int
        }

        let sampledPixels: Int
        let changes: [Change]
    }

    enum Failure: Error { case differentCaptureGeometry }

    struct Frame {
        let tick: UInt64
        let signature: UInt64
        let pixels: [UInt32]?
        let receivedAt: UInt64
        let contentRect: [Double]?
        let screenRect: [Double]?
    }

    private let recordsPixels: Bool
    private let lock = NSLock()
    private var frames: [Frame] = []

    init(recordsPixels: Bool) { self.recordsPixels = recordsPixels }

    func isQuiet(since tick: UInt64) -> Bool {
        lock.withLock {
            guard let baseline = frames.last(where: { $0.tick < tick }) else { return false }
            return frames.allSatisfy { $0.tick < tick || $0.signature == baseline.signature }
        }
    }

    func drain() -> [Frame] {
        lock.withLock {
            let collected = frames
            frames = Array(frames.suffix(1))
            return collected
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        let receivedAt = recordsPixels ? mach_absolute_time() : 0
        guard type == .screen, sample.isValid,
              let attachments = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let status = attachments[.status] as? Int, status == SCFrameStatus.complete.rawValue || status == SCFrameStatus.started.rawValue,
              let tick = attachments[.displayTime] as? UInt64, tick > 0, let buffer = sample.imageBuffer,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var signature: UInt64 = 0xcbf29ce484222325
        var pixels: [UInt32]? = recordsPixels ? [] : nil
        // Sample the workspace interior, away from the sidebar, titlebar, and window edge.
        for y in Swift.stride(from: height / 6, to: height * 9 / 10, by: 8) {
            for x in Swift.stride(from: width / 7, to: width * 19 / 20, by: 8) {
                let pixel = base.load(fromByteOffset: y * stride + x * 4, as: UInt32.self)
                signature = (signature ^ UInt64(pixel)) &* 0x100000001b3
                pixels?.append(pixel)
            }
        }
        let contentRect = recordsPixels ? Self.rect(attachments[.contentRect]) : nil
        let screenRect: [Double]?
        if #available(macOS 13.1, *), recordsPixels { screenRect = Self.rect(attachments[.screenRect]) }
        else { screenRect = nil }
        lock.withLock {
            guard tick > (frames.last?.tick ?? 0) else { return }
            frames.append(Frame(tick: tick, signature: signature, pixels: pixels,
                                receivedAt: receivedAt, contentRect: contentRect, screenRect: screenRect))
        }
    }

    private static func rect(_ value: Any?) -> [Double]? {
        guard let dictionary = value as? [String: Any],
              let rect = CGRect(dictionaryRepresentation: dictionary as CFDictionary),
              !rect.isEmpty, !rect.isInfinite else { return nil }
        return [rect.minX, rect.minY, rect.width, rect.height]
    }

    static func pixelChanges(_ frames: [Frame], from baseline: Frame,
                             latency: (UInt64) -> Double) throws -> WorkspacePixelChanges? {
        guard var previous = baseline.pixels else { return nil }
        let sampledPixels = previous.count
        var changes: [WorkspacePixelChanges.Change] = []
        var signature = baseline.signature
        for frame in frames where frame.signature != signature {
            guard let current = frame.pixels, current.count == sampledPixels else {
                throw Failure.differentCaptureGeometry
            }
            var largest = 0
            var aboveThreshold = 0
            for (before, after) in zip(previous, current) where before != after {
                let blue = abs(Int(before & 255) - Int(after & 255))
                let green = abs(Int((before >> 8) & 255) - Int((after >> 8) & 255))
                let red = abs(Int((before >> 16) & 255) - Int((after >> 16) & 255))
                let delta = max(blue, green, red)
                largest = max(largest, delta)
                if delta > 24 { aboveThreshold += 1 }
            }
            changes.append(.init(inputOffsetMS: latency(frame.tick), largestRGBDelta: largest, pixelsAbove24: aboveThreshold))
            previous = current
            signature = frame.signature
        }
        return WorkspacePixelChanges(sampledPixels: sampledPixels, changes: changes)
    }

    static func timeline(_ frames: [Frame], since input: UInt64, millisecondsPerTick: Double) -> [CapturedFrame] {
        frames.map { frame in
            CapturedFrame(displayOffsetMS: Double(frame.tick - input) * millisecondsPerTick,
                          deliveryDelayMS: (Double(frame.receivedAt) - Double(frame.tick)) * millisecondsPerTick,
                          contentRect: frame.contentRect, screenRect: frame.screenRect)
        }
    }
}
