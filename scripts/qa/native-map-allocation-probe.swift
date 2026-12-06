import AppKit
import ApplicationServices
import ScreenCaptureKit
import Vision

@main @MainActor
struct AllocationProbe {
    enum Failure: Error { case usage, permission, activeFixture, window, foreground, missing(String), trigger(String), report(Int32), exit }
    struct TextHit {
        let text: String
        let rect: CGRect
    }

    struct VisitTiming: Encodable {
        let destination: String
        let inputReturnedMS: Double
        let materialChangesMS: [Double]
        let frames: [WindowFrames.CapturedFrame]
    }

    static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data("Allocation probe: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run() async throws {
        _ = NSApplication.shared
        _ = NSScreen.screens
        let args = CommandLine.arguments
        let timingOnly = args.count == 9 && args[8] == "--timing-only"
        guard (args.count == 8 || timingOnly), ["pointer", "ax", "ax-tree", "idle"].contains(args[5]),
              !timingOnly || ["pointer", "ax"].contains(args[5]), let cycles = Int(args[6]), (1...20).contains(cycles)
        else { throw Failure.usage }
        let app = URL(fileURLWithPath: args[1]), home = URL(fileURLWithPath: args[2])
        let scratch = URL(fileURLWithPath: args[4]), mode = args[5], reportPath = URL(fileURLWithPath: args[7])
        let record = home.appendingPathComponent(".local/state/ebb/server.json")
        guard CGPreflightScreenCaptureAccess(), mode != "pointer" || CGPreflightPostEventAccess(),
              !mode.hasPrefix("ax") || AXIsProcessTrusted() else { throw Failure.permission }
        guard !FileManager.default.fileExists(atPath: record.path) else { throw Failure.activeFixture }
        let settings = NSWorkspace.OpenConfiguration()
        settings.arguments = ["-ApplePersistenceIgnoreState", "YES"]
        var environment = ["EBB_HOME": home.path, "EBB_SANDBOX": "1", "EBB_PORT": args[3], "TMPDIR": scratch.path]
        if !timingOnly { environment["MallocStackLogging"] = "lite" }
        settings.environment = environment
        settings.createsNewApplicationInstance = true
        settings.addsToRecentItems = false
        let process = try await NSWorkspace.shared.openApplication(at: app, configuration: settings)
        let pid = process.processIdentifier
        defer { stop(process) }
        try await Task.sleep(for: .seconds(2))
        guard !process.isTerminated,
              let bytes = try? Data(contentsOf: record),
              let status = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              status["port"] as? Int == Int(args[3]), let helper = status["pid"] as? Int32, helper > 1
        else { throw Failure.exit }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { throw Failure.foreground }

        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 600 })
        else { throw Failure.window }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let capture = SCStreamConfiguration()
        capture.width = Int(window.frame.width)
        capture.height = Int(window.frame.height)
        capture.showsCursor = false
        capture.ignoreShadowsSingleWindow = true
        let first = try await shown("Storage", filter: filter, capture: capture, accurate: true)
        let targets = (mode == "pointer") ? try clickTargets(first, in: window.frame) : [:]
        let ax = mode.hasPrefix("ax") ? AXUIElementCreateApplication(pid) : nil
        if let ax { AXUIElementSetMessagingTimeout(ax, 0.25) }

        let timing = timingOnly ? try await startTiming(filter: filter, capture: capture) : nil
        defer {
            if let timing { timing.stream.stopCapture(completionHandler: { _ in }) }
        }
        try snap(pid: pid, name: "before", directory: reportPath, observesAllocations: !timingOnly)
        var visited: [String] = []
        var chartChildren: [Int] = []
        var visits: [VisitTiming] = []
        let started = ProcessInfo.processInfo.systemUptime
        for n in 1...cycles {
            for destination in ["Browse", "Storage"] {
                let axTarget = try ax.map { try button(destination, app: $0) }
                if let timing { try await timing.waitUntilQuiet() }
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { throw Failure.foreground }
                guard !timingOnly || windowBounds(window.windowID) == window.frame else { throw Failure.window }
                let input = timingOnly ? mach_absolute_time() : 0
                if let axTarget {
                    guard AXUIElementPerformAction(axTarget, kAXPressAction as CFString) == .success else {
                        throw Failure.trigger(destination)
                    }
                } else if let location = targets[destination] {
                    guard let bounds = windowBounds(window.windowID), bounds == window.frame, bounds.contains(location)
                    else { throw Failure.window }
                    try click(location)
                }
                if let timing {
                    let returned = mach_absolute_time()
                    try await Task.sleep(for: .milliseconds(650))
                    visits.append(try timing.visit(destination, input: input, returned: returned))
                    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { throw Failure.foreground }
                    guard windowBounds(window.windowID) == window.frame else { throw Failure.window }
                } else {
                    try await Task.sleep(for: .milliseconds(375))
                }
                let visible = mode == "idle" ? "Storage" : destination
                _ = try await shown(visible, filter: filter, capture: capture)
                visited.append(visible)
                if let ax, mode == "ax-tree" { chartChildren.append(try observeChart(ax)) }
            }
            if n == min(5, cycles) && n != cycles {
                try snap(pid: pid, name: "after-first", directory: reportPath, observesAllocations: !timingOnly)
            }
        }
        try await Task.sleep(for: .seconds(2))
        try snap(pid: pid, name: "after", directory: reportPath, observesAllocations: !timingOnly)
        try snap(pid: helper, name: "helper", directory: reportPath, observesAllocations: !timingOnly)
        print("VISITS " + visited.joined(separator: ","))
        print("AX CHILDREN " + chartChildren.map(String.init).joined(separator: ","))
        print("ELAPSED " + String(ProcessInfo.processInfo.systemUptime - started))
        if timingOnly {
            try JSONEncoder().encode(visits).write(to: reportPath.appendingPathComponent("visits.json"))
        }
        guard process.terminate() else { throw Failure.exit }
        let deadline = ProcessInfo.processInfo.systemUptime + 8
        while !process.isTerminated, ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        guard process.isTerminated, kill(helper, 0) == -1, errno == ESRCH,
              !FileManager.default.fileExists(atPath: record.path) else { throw Failure.exit }
    }

    @MainActor private struct Timing {
        let stream: SCStream
        let frames: WindowFrames
        let millisecondsPerTick: Double
        var quietTicks: UInt64 { UInt64(200 / millisecondsPerTick) }

        func waitUntilQuiet() async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            while !frames.isQuiet(since: mach_absolute_time() - quietTicks) {
                guard ContinuousClock.now < deadline else { throw Failure.missing("quiet baseline") }
                try await Task.sleep(for: .milliseconds(25))
            }
        }

        func visit(_ destination: String, input: UInt64, returned: UInt64) throws -> VisitTiming {
            let end = mach_absolute_time()
            let collected = frames.drain()
            let quietStart = input - quietTicks
            guard let baseline = collected.last(where: { $0.tick < quietStart }),
                  !collected.contains(where: { $0.tick >= quietStart && $0.tick < input && $0.signature != baseline.signature })
            else { throw Failure.missing("baseline for " + destination) }
            let after = collected.filter { $0.tick >= input && $0.tick <= end }
            let changes = try WindowFrames.pixelChanges(after, from: baseline) {
                Double($0 - input) * millisecondsPerTick
            }
            guard let material = changes?.changes.filter({ $0.pixelsAbove24 > 0 }), !material.isEmpty
            else { throw Failure.missing("visible change for " + destination) }
            return VisitTiming(destination: destination, inputReturnedMS: Double(returned - input) * millisecondsPerTick,
                               materialChangesMS: material.map(\.inputOffsetMS),
                               frames: WindowFrames.timeline(after, since: input, millisecondsPerTick: millisecondsPerTick))
        }
    }

    private static func startTiming(filter: SCContentFilter, capture: SCStreamConfiguration) async throws -> Timing {
        var timebase = mach_timebase_info_data_t()
        guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.numer > 0, timebase.denom > 0 else {
            throw Failure.missing("monotonic clock")
        }
        capture.pixelFormat = kCVPixelFormatType_32BGRA
        capture.minimumFrameInterval = CMTime(value: 1, timescale: 120)
        capture.queueDepth = 6
        let stream = SCStream(filter: filter, configuration: capture, delegate: nil)
        let frames = WindowFrames(recordsPixels: true)
        try stream.addStreamOutput(frames, type: .screen, sampleHandlerQueue: DispatchQueue(label: "ebb.qa.visit-frames"))
        try await stream.startCapture()
        return Timing(stream: stream, frames: frames,
                      millisecondsPerTick: Double(timebase.numer) / Double(timebase.denom) / 1_000_000)
    }

    static func shown(_ destination: String, filter: SCContentFilter, capture: SCStreamConfiguration, accurate: Bool = false) async throws -> [TextHit] {
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        var last = ""
        repeat {
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: capture)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = accurate ? .accurate : .fast
            try VNImageRequestHandler(cgImage: image).perform([request])
            let text: [TextHit] = (request.results ?? []).compactMap { result in
                guard let value = result.topCandidates(1).first?.string else { return nil }
                return TextHit(text: value, rect: result.boundingBox)
            }
            last = text.map(\.text).joined(separator: " ").lowercased()
            let storage = last.contains("what is taking up space")
            let browse = last.contains("blocks") && last.contains("filter map contents")
            if destination == "Browse" ? browse && !storage : storage && !browse { return text }
            try await Task.sleep(for: .milliseconds(70))
        } while ProcessInfo.processInfo.systemUptime < deadline
        print("MISSING \(destination): \(last.prefix(800))")
        throw Failure.missing(destination)
    }

    static func clickTargets(_ hits: [TextHit], in frame: CGRect) throws -> [String: CGPoint] {
        var values: [String: CGPoint] = [:]
        for title in ["Storage", "Browse"] {
            guard let target = hits.first(where: { $0.text.caseInsensitiveCompare(title) == .orderedSame && $0.rect.midX < 0.06 }) else { throw Failure.missing(title) }
            values[title] = CGPoint(x: frame.minX + target.rect.midX * frame.width,
                                    y: frame.minY + (1 - target.rect.midY) * frame.height)
        }
        return values
    }

    static func windowBounds(_ id: CGWindowID) -> CGRect? {
        guard let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
              let item = windows.first(where: { $0[kCGWindowNumber as String] as? CGWindowID == id }),
              let bounds = item[kCGWindowBounds as String] as? [String: Any] else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    static func click(_ point: CGPoint) throws {
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        else { throw Failure.trigger("pointer") }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    static func observeChart(_ app: AXUIElement) throws -> Int {
        let pending = (attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).reversed()
        var nodes = Array(pending)
        var count = 0
        var examples: Set<String> = []
        for _ in 0..<700 {
            guard let node = nodes.popLast() else { break }
            let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
                .compactMap { attribute(node, $0) as? String }
            if labels.contains(where: { $0.hasPrefix("Fixture branch") && $0.contains(",") }),
               attribute(node, kAXRoleAttribute) as? String == kAXButtonRole { count += 1 }
            if examples.count < 18 {
                for label in labels where label.contains("Fixture branch") || label.contains("disk map") { examples.insert(label) }
            }
            nodes.append(contentsOf: (attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? []).reversed())
        }
        guard count > 0 else {
            print("AX results " + examples.sorted().joined(separator: " | "))
            throw Failure.missing("accessible map branches")
        }
        return count
    }

    static func button(_ destination: String, app: AXUIElement) throws -> AXUIElement {
        var nodes = (attribute(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        var index = 0
        while index < min(nodes.count, 120) {
            let node = nodes[index]
            index += 1
            if attribute(node, kAXRoleAttribute) as? String == kAXButtonRole,
               [kAXTitleAttribute, kAXDescriptionAttribute].contains(where: { attribute(node, $0) as? String == destination }) {
                return node
            }
            nodes.append(contentsOf: attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? [])
        }
        throw Failure.missing(destination)
    }

    private static func stop(_ process: NSRunningApplication) {
        guard !process.isTerminated else { return }
        _ = process.terminate()
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while !process.isTerminated && ProcessInfo.processInfo.systemUptime < deadline {
            RunLoop.current.run(until: .now + 0.02)
        }
    }

    private static func reportAllocations(pid: pid_t, name: String, directory: URL) throws {
        let location = directory.appendingPathComponent(name + ".txt")
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/usr/bin/leaks")
        command.arguments = ["-quiet", "--noContent", String(pid)]
        FileManager.default.createFile(atPath: location.path, contents: nil)
        let out = try FileHandle(forWritingTo: location)
        defer { try? out.close() }
        command.standardOutput = out
        command.standardError = out
        try command.run()
        command.waitUntilExit()
        guard [0, 1].contains(command.terminationStatus),
              try String(contentsOf: location, encoding: .utf8).contains("leaked bytes") else { throw Failure.report(command.terminationStatus) }
    }

    static func snap(pid: pid_t, name: String, directory: URL, observesAllocations: Bool) throws {
        if observesAllocations { try reportAllocations(pid: pid, name: name, directory: directory) }
        var usage = rusage_info_v4()
        var timebase = mach_timebase_info_data_t()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        guard result == 0, usage.ri_proc_exit_abstime == 0,
              mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.denom > 0 else { throw Failure.report(pid) }
        let cpu = UInt64(Double(usage.ri_user_time + usage.ri_system_time) * Double(timebase.numer) / Double(timebase.denom))
        let counters: [String: UInt64] = [
            "start": usage.ri_proc_start_abstime, "cpuNS": cpu, "rss": usage.ri_resident_size,
            "footprint": usage.ri_phys_footprint, "peakFootprint": usage.ri_lifetime_max_phys_footprint,
            "readBytes": usage.ri_diskio_bytesread, "writtenBytes": usage.ri_diskio_byteswritten,
            "wakeups": usage.ri_interrupt_wkups
        ]
        try JSONEncoder().encode(counters).write(to: directory.appendingPathComponent(name + ".json"))
    }
}
