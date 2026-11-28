import AppKit
import ApplicationServices
import ScreenCaptureKit

@MainActor
enum NativeNavigationProbe {
    enum Route {
        case browse, browsePointer(root: String), duplicates
    }

    @MainActor private struct Step {
        enum Input {
            case accessibility
            case mapHover
            case mapClick
            case buttonClick
        }

        let destination: String
        let action: String
        let requiredLabels: [String]
        let checksSelection: Bool
        let opensKeeperPreview: Bool
        var input: Input = .accessibility
        var hoverBranch: String?
        var usesBranchHeader = false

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

        init(destination: String, action: String, input: Input, requiredLabels: [String] = [],
             hoverBranch: String? = nil, usesBranchHeader: Bool = false) {
            self.destination = destination
            self.action = action
            self.input = input
            self.requiredLabels = requiredLabels
            self.hoverBranch = hoverBranch
            self.usesBranchHeader = usesBranchHeader
            checksSelection = false
            opensKeeperPreview = false
        }

        static func pointerSteps(mode: String, root: String) -> [Self] {
            let branch = "Fixture branch 6"
            let rootName = URL(fileURLWithPath: root).lastPathComponent
            let usesBranchHeader = mode == "Blocks"
            return [
                .init(destination: mode + " mode", action: mode, input: .accessibility, requiredLabels: [rootName]),
                .init(destination: mode + " hover", action: branch, input: .mapHover,
                      hoverBranch: branch, usesBranchHeader: usesBranchHeader),
                .init(destination: mode + " enter folder", action: branch, input: .mapClick,
                      requiredLabels: ["Current folder " + root + "/" + branch], usesBranchHeader: usesBranchHeader),
                .init(destination: mode + " parent", action: "Parent folder", input: .buttonClick,
                      requiredLabels: [rootName])
            ]
        }

        static func duplicateSteps(cycle: Int) -> [Self] {
            let restoringPreviews = cycle > 0
            let duplicates = Self(section: "Duplicates", heading: "4 identical copies",
                                  additionalLabels: restoringPreviews ? [keptPreview, comparedPreview] : [])
            let compare = Self(comparisonForward: cycle.isMultiple(of: 2), expectsCachedPreview: restoringPreviews)
            let storage = Self(section: "Storage", heading: "What is taking up space")
            if restoringPreviews { return [duplicates, compare, storage] }
            return [duplicates, .init(preview: "Read kept preview", opensKeeperPreview: true),
                    .init(preview: "Read comparison preview", opensKeeperPreview: false), compare,
                    .init(preview: "Read alternate preview", opensKeeperPreview: false), storage]
        }
    }

    private static let keptPreview = "Loaded preview · Kept copy"
    private static let comparedPreview = "Loaded preview · Comparison copy"

    struct Observation: Encodable {
        let destination: String
        let inputSource: String
        let verifiedLabels: [String]
        let targetReached: Bool
        let pressReturnedMS: Double
        let inputToContentMS: Double?
        let changedFrameIntervalsMS: [Double]
        let lastContentChangeMS: Double?
        let workspacePixelChanges: WorkspacePixelChanges?
        let completeFrames: Int
        let windowBefore: [Double]
        let windowAfter: [Double]
        let foregroundBefore: Bool
        let foregroundAfter: Bool
        let uncoveredByOtherAppsBefore: Bool
        let uncoveredByOtherAppsAfter: Bool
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

    private enum Failure: Error {
        case permission, window, clock, press(String, AXError), missingButton(String), destination(String, String)
        case pointerTarget(String), pointerEvent(String)
        case movingBeforeInput, missingFrame(String), differentCaptureGeometry(String)
        case coveredWindow(String, phase: String, owner: String?, layer: Int?, bounds: CGRect?)
        case inactiveWindow(String, phase: String, frontmost: String?)
    }

    static func walkDuplicatePreviews(pid: pid_t, cycles: Int,
                                      cycleCompleted: (Int) throws -> Void) async throws -> [String] {
        let accessibility = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(accessibility, 0.25)
        var completedSteps: [String] = []
        for cycle in 0..<cycles {
            for step in Step.duplicateSteps(cycle: cycle) {
                try input(for: step, in: accessibility).perform(step.destination)
                // Give real view updates and the first preview reads time to settle before querying AX.
                try await Task.sleep(for: .milliseconds(400))
                let deadline = ContinuousClock.now + .seconds(2)
                while true {
                    let labels = NativeLaunchProbe.windowLabels(accessibility, deadline: ProcessInfo.processInfo.systemUptime + 0.25)
                    do {
                        try verify(step, labels: labels, in: accessibility)
                        break
                    } catch {
                        guard ContinuousClock.now < deadline else { throw error }
                        try await Task.sleep(for: .milliseconds(100))
                    }
                }
                completedSteps.append(step.destination)
            }
            try cycleCompleted(cycle + 1)
        }
        return completedSteps
    }

    static func measure(pid: pid_t, cycles: Int, route: Route,
                        cycleCompleted: (Int) throws -> Void) async throws -> [Observation] {
        guard CGPreflightScreenCaptureAccess() else { throw Failure.permission }
        guard let app = NSRunningApplication(processIdentifier: pid) else { throw Failure.window }
        let accessibility = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(accessibility, 0.25)
        try await bringToFront(app, accessibility: accessibility, destination: "Storage")
        if case .duplicates = route { try positionFixtureWindow(accessibility) }
        var initialPointer: CGPoint?
        var lastInjectedPointer: CGPoint?
        if case .browsePointer = route {
            guard CGPreflightPostEventAccess() else { throw Failure.permission }
            try positionFixtureWindow(accessibility)
            initialPointer = CGEvent(source: nil)?.location
        }
        defer {
            if let initialPointer, let lastInjectedPointer, let current = CGEvent(source: nil)?.location,
               hypot(current.x - lastInjectedPointer.x, current.y - lastInjectedPointer.y) <= 2 {
                CGWarpMouseCursorPosition(initialPointer)
            }
        }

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
        let collector = WindowFrames(recordsPixels: ProcessInfo.processInfo.environment["EBB_QA_CAPTURE_PIXEL_DELTAS"] == "1")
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
                case .browsePointer(let root):
                    steps = [.init(section: "Browse", heading: "Rings")] +
                        Step.pointerSteps(mode: "Blocks", root: root) +
                        Step.pointerSteps(mode: "Columns", root: root) + [storage]
                case .duplicates:
                    steps = Step.duplicateSteps(cycle: cycle)
                }
                for step in steps {
                    let destination = step.destination
                    guard let mainWindow = mainWindow(accessibility) else { throw Failure.window }
                    let input = try input(for: step, in: accessibility, window: mainWindow)
                    guard let before = frame(mainWindow) else { throw Failure.window }
                    if let branch = step.hoverBranch {
                        try checkVisibility(window, pid: pid, destination: destination, phase: "before pointer parking")
                        lastInjectedPointer = try await parkPointer(awayFrom: branch, in: accessibility, window: mainWindow)
                    }
                    let settlingDeadline = ProcessInfo.processInfo.systemUptime + 3
                    while !collector.isQuiet(since: mach_absolute_time() - quietTicks) {
                        guard ProcessInfo.processInfo.systemUptime < settlingDeadline else { throw Failure.movingBeforeInput }
                        try await Task.sleep(for: .milliseconds(30))
                    }
                    try checkVisibility(window, pid: pid, destination: destination, phase: "before input")
                    let tick = mach_absolute_time()
                    try input.perform(destination)
                    let pressReturned = mach_absolute_time()
                    if let point = input.pointerLocation { lastInjectedPointer = point }
                    try await Task.sleep(for: .milliseconds(650))
                    let end = mach_absolute_time()
                    try checkVisibility(window, pid: pid, destination: destination, phase: "after input")
                    guard let after = frame(mainWindow) else { throw Failure.window }
                    if let point = input.pointerLocation {
                        guard let current = CGEvent(source: nil)?.location,
                              hypot(current.x - point.x, current.y - point.y) <= 2
                        else { throw Failure.pointerEvent(destination) }
                    }
                    let labels = NativeLaunchProbe.windowLabels(accessibility, deadline: ProcessInfo.processInfo.systemUptime + 0.25)
                    try verify(step, labels: labels, in: accessibility)
                    var verifiedLabels = step.requiredLabels
                    var targetReached = true
                    if let branch = step.hoverBranch {
                        if let caption = hoverCaption(for: branch, in: labels) {
                            verifiedLabels.append(caption)
                        } else {
                            targetReached = false
                        }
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
                    guard !targetReached || !changes.isEmpty else { throw Failure.missingFrame(destination) }
                    let latency: (UInt64) -> Double = { Double($0 - tick) * millisecondsPerTick }
                    let pixelChanges = try pixelChanges(afterInput, from: baseline, destination: destination, latency: latency)
                    observations.append(Observation(destination: destination, inputSource: input.source,
                        verifiedLabels: verifiedLabels, targetReached: targetReached,
                        pressReturnedMS: Double(pressReturned - tick) * millisecondsPerTick,
                        inputToContentMS: targetReached ? changes.first.map(latency) : nil,
                        changedFrameIntervalsMS: zip(changes, changes.dropFirst()).map { Double($1 - $0) * millisecondsPerTick },
                        lastContentChangeMS: targetReached ? changes.last.map(latency) : nil,
                        workspacePixelChanges: pixelChanges,
                        completeFrames: afterInput.count, windowBefore: before, windowAfter: after,
                        foregroundBefore: true, foregroundAfter: true,
                        uncoveredByOtherAppsBefore: true, uncoveredByOtherAppsAfter: true))
                }
                try cycleCompleted(cycle + 1)
            }
        } catch {
            try? await stream.stopCapture()
            throw error
        }
        try await stream.stopCapture()
        return observations
    }

    private static func pixelChanges(_ frames: [WindowFrames.Frame], from baseline: WindowFrames.Frame,
                                     destination: String, latency: (UInt64) -> Double) throws -> WorkspacePixelChanges? {
        guard var previous = baseline.pixels else { return nil }
        let sampledPixels = previous.count
        var changes: [WorkspacePixelChanges.Change] = []
        var signature = baseline.signature
        for frame in frames where frame.signature != signature {
            guard let current = frame.pixels, current.count == sampledPixels else {
                throw Failure.differentCaptureGeometry(destination)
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

    private static func verify(_ step: Step, labels: Set<String>, in accessibility: AXUIElement) throws {
        if step.checksSelection {
            let selected = try button(step.action, in: accessibility)
            guard attribute(selected, kAXValueAttribute) as? String == "Selected"
            else { throw Failure.destination(step.destination, "sidebar selection") }
        }
        if step.input == .buttonClick {
            let parent = try button(step.action, in: accessibility)
            guard attribute(parent, kAXEnabledAttribute) as? Bool == false
            else { throw Failure.destination(step.destination, "At the saved root") }
        }
        if let missing = step.requiredLabels.first(where: { !labels.contains($0) }) {
            throw Failure.destination(step.destination, missing)
        }
    }

    private static func hoverCaption(for branch: String, in labels: Set<String>) -> String? {
        labels.first { $0.hasPrefix(branch + ", ") && $0.hasSuffix(" of this folder") }
    }

    private static func parkPointer(awayFrom branch: String, in accessibility: AXUIElement,
                                    window: AXUIElement) async throws -> CGPoint {
        guard let frame = geometry(window) else { throw Failure.window }
        let point = CGPoint(x: frame.minX + 12, y: frame.minY + 90)
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point,
                                  mouseButton: .left) else { throw Failure.pointerEvent("parking") }
        event.post(tap: .cghidEventTap)
        let deadline = ContinuousClock.now + .seconds(2)
        repeat {
            try await Task.sleep(for: .milliseconds(30))
            let labels = NativeLaunchProbe.windowLabels(accessibility, deadline: ProcessInfo.processInfo.systemUptime + 0.25)
            if let current = CGEvent(source: nil)?.location, hypot(current.x - point.x, current.y - point.y) <= 2,
               hoverCaption(for: branch, in: labels) == nil { return point }
        } while ContinuousClock.now < deadline
        throw Failure.destination("Pointer parking", "The branch did not clear before input")
    }

    private static func positionFixtureWindow(_ accessibility: AXUIElement) throws {
        guard let window = mainWindow(accessibility), let rect = geometry(window) else { throw Failure.window }
        let screen = CGDisplayBounds(CGMainDisplayID())
        // Keep the owned window left of the notification stack without
        // changing system settings or dismissing the owner's notifications.
        guard screen.width >= rect.width, screen.height >= rect.height else { throw Failure.window }
        var point = CGPoint(x: screen.minX + min(24, (screen.width - rect.width) / 2),
                            y: screen.minY + min(64, (screen.height - rect.height) / 2))
        guard let position = AXValueCreate(.cgPoint, &point),
              AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position) == .success
        else { throw Failure.window }
    }

    private enum Input {
        case accessibility(AXUIElement)
        case pointerMove(CGEvent)
        case pointerClick(down: CGEvent, up: CGEvent)

        var source: String {
            switch self {
            case .accessibility: "accessibility"
            case .pointerMove: "synthetic-pointer-move"
            case .pointerClick: "synthetic-pointer-click"
            }
        }

        var pointerLocation: CGPoint? {
            switch self {
            case .accessibility: nil
            case .pointerMove(let event), .pointerClick(let event, _): event.location
            }
        }

        func perform(_ destination: String) throws {
            switch self {
            case .accessibility(let element):
                let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
                guard result == .success else { throw Failure.press(destination, result) }
            case .pointerMove(let event):
                event.post(tap: .cghidEventTap)
            case .pointerClick(let down, let up):
                down.setIntegerValueField(.mouseEventClickState, value: 1)
                up.setIntegerValueField(.mouseEventClickState, value: 1)
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }
        }
    }

    private static func input(for step: Step, in accessibility: AXUIElement, window: AXUIElement? = nil) throws -> Input {
        switch step.input {
        case .accessibility:
            return .accessibility(try button(step.action, in: accessibility, preferLeftmost: step.opensKeeperPreview))
        case .mapHover, .mapClick, .buttonClick:
            let target = try button(step.action, in: accessibility, startsWith: step.input != .buttonClick)
            guard let window, let rect = geometry(target), let windowBounds = geometry(window), windowBounds.contains(rect)
            else { throw Failure.pointerTarget(step.destination) }
            // A Blocks branch encloses its children, leaving the top edge
            // beside the label as the branch's own pointer target.
            let y = step.usesBranchHeader ? rect.minY + min(12, rect.height / 2) : rect.midY
            let point = CGPoint(x: rect.midX, y: y)
            if step.input == .mapHover, let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                                           mouseCursorPosition: point, mouseButton: .left) {
                return .pointerMove(move)
            }
            if step.input != .mapHover,
               let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
               let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left) {
                return .pointerClick(down: down, up: up)
            }
            throw Failure.pointerEvent(step.destination)
        }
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

    private static func button(_ name: String, in accessibility: AXUIElement, preferLeftmost: Bool = false,
                               startsWith: Bool = false) throws -> AXUIElement {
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
            let matches = [values[1] as? String, values[2] as? String].compactMap { $0 }.contains {
                startsWith ? $0.hasPrefix(name + ", ") : $0 == name
            }
            if values[0] as? String == kAXButtonRole, matches,
               !startsWith || (attribute(element, kAXHelpAttribute) as? String)?.isEmpty != false {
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
        let pixels: [UInt32]?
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
        lock.withLock {
            guard tick > (frames.last?.tick ?? 0) else { return }
            frames.append(Frame(tick: tick, signature: signature, pixels: pixels))
        }
    }
}
