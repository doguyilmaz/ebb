import AppKit
import ApplicationServices
import ScreenCaptureKit

@MainActor
enum NativeNavigationProbe {
    struct Observation: Encodable {
        let destination: String
        let pressReturnedMS: Double
        let inputToContentMS: Double
        let changedFrameIntervalsMS: [Double]
        let lastContentChangeMS: Double
        let completeFrames: Int
        let windowBefore: [Double]
        let windowAfter: [Double]
        let foregroundBefore: Bool
        let foregroundAfter: Bool
    }

    private enum Failure: Error {
        case permission, window, clock, press(String, AXError), missingButton(String), destination(String), movingBeforeInput, missingFrame(String)
    }

    static func measure(pid: pid_t, cycles: Int) async throws -> [Observation] {
        guard CGPreflightScreenCaptureAccess() else { throw Failure.permission }
        let accessibility = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(accessibility, 0.25)
        AXUIElementSetAttributeValue(accessibility, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        try await Task.sleep(for: .seconds(1))

        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: {
            $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 600
        }) else { throw Failure.window }
        let scale = min(1, 920 / window.frame.width)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(window.frame.width * scale)
        configuration.height = Int(window.frame.height * scale)
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 120)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.showsCursor = false
        configuration.queueDepth = 6
        var timebase = mach_timebase_info_data_t()
        guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.numer > 0, timebase.denom > 0 else { throw Failure.clock }
        let millisecondsPerTick = Double(timebase.numer) / Double(timebase.denom) / 1_000_000
        let quietTicks = UInt64(200 / millisecondsPerTick)
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration, delegate: nil)
        let collector = WindowFrames()
        try stream.addStreamOutput(collector, type: .screen, sampleHandlerQueue: DispatchQueue(label: "ebb.qa.window-frames"))
        try await stream.startCapture()
        var observations: [Observation] = []
        do {
            for _ in 0..<cycles {
                for destination in ["Browse", "Storage"] {
                    guard let mainWindow = mainWindow(accessibility) else { throw Failure.window }
                    if NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
                        AXUIElementSetAttributeValue(accessibility, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
                        AXUIElementPerformAction(mainWindow, kAXRaiseAction as CFString)
                    }
                    let target = try button(destination, in: accessibility)
                    guard let before = frame(mainWindow) else { throw Failure.window }
                    let settlingDeadline = ProcessInfo.processInfo.systemUptime + 3
                    while !collector.isQuiet(since: mach_absolute_time() - quietTicks) {
                        guard ProcessInfo.processInfo.systemUptime < settlingDeadline else { throw Failure.movingBeforeInput }
                        try await Task.sleep(for: .milliseconds(30))
                    }
                    let foregroundBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
                    let tick = mach_absolute_time()
                    let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
                    let pressReturned = mach_absolute_time()
                    guard result == .success else { throw Failure.press(destination, result) }
                    try await Task.sleep(for: .milliseconds(650))
                    let end = mach_absolute_time()
                    let foregroundAfter = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
                    guard let after = frame(mainWindow) else { throw Failure.window }
                    let selected = try button(destination, in: accessibility)
                    let labels = NativeLaunchProbe.windowLabels(accessibility, deadline: ProcessInfo.processInfo.systemUptime + 0.25)
                    let heading = destination == "Browse" ? "Rings" : "What is taking up space"
                    guard attribute(selected, kAXValueAttribute) as? String == "Selected", labels.contains(heading)
                    else { throw Failure.destination(destination) }
                    let frames = collector.drain()
                    let quietStart = tick - quietTicks
                    guard let baseline = frames.last(where: { $0.tick < quietStart }) else { throw Failure.missingFrame(destination) }
                    guard !frames.contains(where: { $0.tick >= quietStart && $0.tick < tick && $0.signature != baseline.signature })
                    else { throw Failure.movingBeforeInput }
                    let afterInput = frames.filter { $0.tick >= tick && $0.tick <= end }
                    var signature = baseline.signature
                    let changes = afterInput.filter { frame in
                        defer { signature = frame.signature }
                        return frame.signature != signature
                    }.map(\.tick)
                    guard let first = changes.first, let last = changes.last else { throw Failure.missingFrame(destination) }
                    observations.append(Observation(destination: destination,
                        pressReturnedMS: Double(pressReturned - tick) * millisecondsPerTick,
                        inputToContentMS: Double(first - tick) * millisecondsPerTick,
                        changedFrameIntervalsMS: zip(changes, changes.dropFirst()).map { Double($1 - $0) * millisecondsPerTick },
                        lastContentChangeMS: Double(last - tick) * millisecondsPerTick,
                        completeFrames: afterInput.count, windowBefore: before, windowAfter: after,
                        foregroundBefore: foregroundBefore, foregroundAfter: foregroundAfter))
                }
            }
        } catch {
            try? await stream.stopCapture()
            throw error
        }
        try await stream.stopCapture()
        return observations
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func button(_ name: String, in accessibility: AXUIElement) throws -> AXUIElement {
        var nodes = attribute(accessibility, kAXWindowsAttribute) as? [AXUIElement] ?? []
        var index = 0
        while index < min(nodes.count, 100) {
            let element = nodes[index]
            index += 1
            if attribute(element, kAXRoleAttribute) as? String == kAXButtonRole,
               [kAXTitleAttribute, kAXDescriptionAttribute].contains(where: { attribute(element, $0) as? String == name }) {
                return element
            }
            nodes.append(contentsOf: attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [])
        }
        throw Failure.missingButton(name)
    }

    private static func geometry(_ element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute) as? NSObject,
              let size = attribute(element, kAXSizeAttribute) as? NSObject,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions), dimensions.width > 0, dimensions.height > 0 else { return nil }
        return CGRect(origin: origin, size: dimensions)
    }

    private static func mainWindow(_ app: AXUIElement) -> AXUIElement? {
        (attribute(app, kAXWindowsAttribute) as? [AXUIElement])?.first { (geometry($0)?.width ?? 0) > 600 }
    }

    private static func frame(_ window: AXUIElement) -> [Double]? {
        geometry(window).map { [$0.minX, $0.minY, $0.width, $0.height] }
    }
}

private final class WindowFrames: NSObject, SCStreamOutput, @unchecked Sendable {
    struct Frame {
        let tick: UInt64
        let signature: UInt64
    }

    private let lock = NSLock()
    private var frames: [Frame] = []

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
        // Sample the workspace interior, away from the sidebar, titlebar, and window edge.
        for y in Swift.stride(from: height / 6, to: height * 9 / 10, by: 8) {
            for x in Swift.stride(from: width / 7, to: width * 19 / 20, by: 8) {
                let pixel = base.load(fromByteOffset: y * stride + x * 4, as: UInt32.self)
                signature = (signature ^ UInt64(pixel)) &* 0x100000001b3
            }
        }
        lock.withLock {
            guard tick > (frames.last?.tick ?? 0) else { return }
            frames.append(Frame(tick: tick, signature: signature))
        }
    }
}
