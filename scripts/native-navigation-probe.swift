import AppKit
import ApplicationServices
import ScreenCaptureKit

@MainActor
enum NativeNavigationProbe {
    enum Route {
        case browse, duplicates
    }

    @MainActor private struct Step {
        let destination: String
        let action: String
        let requiredLabels: [String]
        let checksSelection: Bool
        let opensKeeperPreview: Bool

        init(section: String, heading: String, additionalLabels: [String] = []) {
            destination = section
            action = section
            requiredLabels = [heading] + additionalLabels
            checksSelection = true
            opensKeeperPreview = false
        }

        init(comparisonForward: Bool, expectsCachedPreview: Bool) {
            destination = "Compare copy"
            action = comparisonForward ? "Next comparison copy" : "Previous comparison copy"
            requiredLabels = [comparisonForward ? "Extra copy 2 of 3" : "Extra copy 1 of 3", NativeNavigationProbe.keptPreview]
                + (expectsCachedPreview ? [NativeNavigationProbe.comparedPreview] : [])
            checksSelection = false
            opensKeeperPreview = false
        }

        init(preview: String, opensKeeperPreview: Bool) {
            destination = preview
            action = "Load preview"
            requiredLabels = opensKeeperPreview ? [NativeNavigationProbe.keptPreview] : [
                NativeNavigationProbe.keptPreview, NativeNavigationProbe.comparedPreview,
            ]
            checksSelection = false
            self.opensKeeperPreview = opensKeeperPreview
        }
    }

    private static let keptPreview = "Loaded preview · Kept copy"
    private static let comparedPreview = "Loaded preview · Comparison copy"

    struct Observation: Encodable {
        let destination: String
        let verifiedLabels: [String]
        let pressReturnedMS: Double
        let inputToContentMS: Double
        let changedFrameIntervalsMS: [Double]
        let lastContentChangeMS: Double
        let completeFrames: Int
        let windowBefore: [Double]
        let windowAfter: [Double]
        let foregroundBefore: Bool
        let foregroundAfter: Bool
        let uncoveredByOtherAppsBefore: Bool
        let uncoveredByOtherAppsAfter: Bool
    }

    private enum Failure: Error {
        case permission, window, clock, press(String, AXError), missingButton(String), destination(String, String)
        case movingBeforeInput, missingFrame(String)
        case coveredWindow(String, phase: String, owner: String?, layer: Int?, bounds: CGRect?)
        case inactiveWindow(String, phase: String, frontmost: String?)
    }

    static func measure(pid: pid_t, cycles: Int, route: Route) async throws -> [Observation] {
        guard CGPreflightScreenCaptureAccess() else { throw Failure.permission }
        guard let app = NSRunningApplication(processIdentifier: pid) else { throw Failure.window }
        let accessibility = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(accessibility, 0.25)
        try await bringToFront(app, accessibility: accessibility, destination: "Storage")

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
            for cycle in 0..<cycles {
                let storage = Step(section: "Storage", heading: "What is taking up space")
                let steps: [Step]
                switch route {
                case .browse:
                    steps = [.init(section: "Browse", heading: "Rings"), storage]
                case .duplicates:
                    let restoringPreviews = cycle > 0
                    let duplicates = Step(section: "Duplicates", heading: "4 identical copies",
                                          additionalLabels: restoringPreviews ? [keptPreview, comparedPreview] : [])
                    let compare = Step(comparisonForward: cycle.isMultiple(of: 2), expectsCachedPreview: restoringPreviews)
                    steps = restoringPreviews ? [duplicates, compare, storage] : [
                        duplicates,
                        .init(preview: "Read kept preview", opensKeeperPreview: true),
                        .init(preview: "Read comparison preview", opensKeeperPreview: false),
                        compare,
                        .init(preview: "Read alternate preview", opensKeeperPreview: false),
                        storage,
                    ]
                }
                for step in steps {
                    let destination = step.destination
                    guard let mainWindow = mainWindow(accessibility) else { throw Failure.window }
                    let target = try button(step.action, in: accessibility, preferLeftmost: step.opensKeeperPreview)
                    guard let before = frame(mainWindow) else { throw Failure.window }
                    let settlingDeadline = ProcessInfo.processInfo.systemUptime + 3
                    while !collector.isQuiet(since: mach_absolute_time() - quietTicks) {
                        guard ProcessInfo.processInfo.systemUptime < settlingDeadline else { throw Failure.movingBeforeInput }
                        try await Task.sleep(for: .milliseconds(30))
                    }
                    try checkVisibility(window, pid: pid, destination: destination, phase: "before input")
                    let tick = mach_absolute_time()
                    let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
                    let pressReturned = mach_absolute_time()
                    guard result == .success else { throw Failure.press(destination, result) }
                    try await Task.sleep(for: .milliseconds(650))
                    let end = mach_absolute_time()
                    try checkVisibility(window, pid: pid, destination: destination, phase: "after input")
                    guard let after = frame(mainWindow) else { throw Failure.window }
                    let labels = NativeLaunchProbe.windowLabels(accessibility, deadline: ProcessInfo.processInfo.systemUptime + 0.25)
                    if step.checksSelection {
                        let selected = try button(step.action, in: accessibility)
                        guard attribute(selected, kAXValueAttribute) as? String == "Selected"
                        else { throw Failure.destination(destination, "sidebar selection") }
                    }
                    for label in step.requiredLabels where !labels.contains(label) {
                        throw Failure.destination(destination, label)
                    }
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
                        verifiedLabels: step.requiredLabels,
                        pressReturnedMS: Double(pressReturned - tick) * millisecondsPerTick,
                        inputToContentMS: Double(first - tick) * millisecondsPerTick,
                        changedFrameIntervalsMS: zip(changes, changes.dropFirst()).map { Double($1 - $0) * millisecondsPerTick },
                        lastContentChangeMS: Double(last - tick) * millisecondsPerTick,
                        completeFrames: afterInput.count, windowBefore: before, windowAfter: after,
                        foregroundBefore: true, foregroundAfter: true,
                        uncoveredByOtherAppsBefore: true, uncoveredByOtherAppsAfter: true))
                }
            }
        } catch {
            try? await stream.stopCapture()
            throw error
        }
        try await stream.stopCapture()
        return observations
    }

    private static func bringToFront(_ app: NSRunningApplication, accessibility: AXUIElement, destination: String) async throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier else { return }
        app.activate(options: [])
        AXUIElementSetAttributeValue(accessibility, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if let window = mainWindow(accessibility) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        let deadline = ContinuousClock.now + .seconds(2)
        while NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            guard !app.isTerminated, ContinuousClock.now < deadline else {
                let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                throw Failure.inactiveWindow(destination, phase: "activation", frontmost: frontmost)
            }
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    private static func checkVisibility(_ window: SCWindow, pid: pid_t, destination: String, phase: String) throws {
        let frontmost = NSWorkspace.shared.frontmostApplication
        guard frontmost?.processIdentifier == pid else {
            throw Failure.inactiveWindow(destination, phase: phase, frontmost: frontmost?.bundleIdentifier)
        }
        // The independent stream can still produce frames under ordinary covering windows.
        // Check other apps' windows at app window levels. The benchmark app's
        // own tooltips are separate windows and system overlays use higher levels.
        let options: CGWindowListOption = [.optionOnScreenAboveWindow, .optionIncludingWindow, .excludeDesktopElements]
        guard let stack = CGWindowListCopyWindowInfo(options, window.windowID) as? [[String: Any]],
              let index = stack.firstIndex(where: { ($0[kCGWindowNumber as String] as? CGWindowID) == window.windowID }),
              let windowBounds = bounds(stack[index]) else { throw Failure.window }
        let insideWindow = windowBounds.insetBy(dx: 2, dy: 2)
        let appWindowLevels = CGWindowLevelForKey(.normalWindow)...CGWindowLevelForKey(.modalPanelWindow)
        if let covering = stack[..<index].first(where: { candidate in
            guard let ownerPID = candidate[kCGWindowOwnerPID as String] as? pid_t, ownerPID != pid,
                  let level = candidate[kCGWindowLayer as String] as? CGWindowLevel,
                  appWindowLevels.contains(level), (candidate[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let candidateBounds = bounds(candidate) else { return false }
            return candidateBounds.intersects(insideWindow)
        }) {
            let owner = (covering[kCGWindowOwnerPID as String] as? pid_t)
                .flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
            throw Failure.coveredWindow(destination, phase: phase, owner: owner,
                                        layer: covering[kCGWindowLayer as String] as? Int, bounds: bounds(covering))
        }
    }

    private static func bounds(_ info: [String: Any]) -> CGRect? {
        guard let dictionary = info[kCGWindowBounds as String] as? [String: Any] else { return nil }
        return CGRect(dictionaryRepresentation: dictionary as CFDictionary)
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func button(_ name: String, in accessibility: AXUIElement, preferLeftmost: Bool = false) throws -> AXUIElement {
        var nodes = attribute(accessibility, kAXWindowsAttribute) as? [AXUIElement] ?? []
        var index = 0
        var leftmost: (element: AXUIElement, x: CGFloat)?
        let properties = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXChildrenAttribute] as CFArray
        let deadline = ContinuousClock.now + .seconds(1)
        while index < min(nodes.count, 320), ContinuousClock.now < deadline {
            let element = nodes[index]
            index += 1
            var response: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, properties, [], &response) == .success,
                  let values = response as? [Any], values.count == 4 else { continue }
            if values[0] as? String == kAXButtonRole, values[1] as? String == name || values[2] as? String == name {
                if !preferLeftmost { return element }
                if let x = geometry(element)?.midX, x < (leftmost?.x ?? .infinity) {
                    leftmost = (element, x)
                }
            }
            if let children = values[3] as? [AXUIElement] { nodes.append(contentsOf: children) }
        }
        if let leftmost { return leftmost.element }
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
