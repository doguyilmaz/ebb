import AppKit
import ApplicationServices

@main
@MainActor
struct NativeLaunchProbe {
    private struct Sample: Encodable {
        var windowMS: Double?
        var helperRecordMS: Double?
        var openingAccessibilityMS: Double?
        var workspaceAccessibilityMS: Double?
        var folderMapAccessibilityMS: Double?
        var windowFrames: [WindowObservation] = []
        var accessibilityReads = 0
        var longestAccessibilityReadMS = 0.0
    }

    private struct WindowObservation: Encodable {
        var ms: Double
        var bounds: [Int]
    }

    private enum Failure: Error {
        case usage, accessibilityUnavailable, helperAlreadyRunning
        case missingMilestone, unexpectedWorkspace, appDidNotExit, helperDidNotExit
    }

    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("Native launch probe: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run() throws {
        let args = CommandLine.arguments
        guard args.count == 6, let port = Int(args[3]), (1...65535).contains(port), ["empty", "saved"].contains(args[4])
        else { throw Failure.usage }
        guard AXIsProcessTrusted(), !NSScreen.screens.isEmpty else { throw Failure.accessibilityUnavailable }

        let app = URL(fileURLWithPath: args[1], isDirectory: true)
        let home = URL(fileURLWithPath: args[2], isDirectory: true)
        let record = home.appendingPathComponent(".local/state/ebb/server.json")
        guard !FileManager.default.fileExists(atPath: record.path) else { throw Failure.helperAlreadyRunning }

        let process = Process()
        process.executableURL = app.appendingPathComponent("Contents/MacOS/EbbDesktop")
        process.arguments = ["-ApplePersistenceIgnoreState", "YES"]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "EBB_HOME": home.path, "EBB_SANDBOX": "1", "EBB_PORT": String(port), "TMPDIR": args[5]
        ]) { _, value in value }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.standardError
        let saved = args[4] == "saved"
        let start = ProcessInfo.processInfo.systemUptime
        try process.run()
        var finished = false
        defer { if !finished { _ = stop(process) } }

        let accessibility = AXUIElementCreateApplication(process.processIdentifier)
        AXUIElementSetMessagingTimeout(accessibility, 0.1)
        let deadline = start + 12
        var nextAccessibilityRead = start
        var sample = Sample()
        var helperPID: Int32?
        var completeAt: Double?
        while process.isRunning, ProcessInfo.processInfo.systemUptime < deadline {
            if helperPID == nil,
               let data = try? Data(contentsOf: record),
               let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               value["port"] as? Int == port, let pid = value["pid"] as? Int32, pid > 1 {
                helperPID = pid
                sample.helperRecordMS = elapsed(since: start)
            }
            if let frame = windowFrame(pid: process.processIdentifier) {
                let observed = elapsed(since: start)
                if sample.windowMS == nil { sample.windowMS = observed }
                if frame != sample.windowFrames.last?.bounds {
                    sample.windowFrames.append(WindowObservation(ms: observed, bounds: frame))
                }
            }
            let beforeRead = ProcessInfo.processInfo.systemUptime
            if let completeAt, beforeRead >= completeAt + 0.16 { break }
            if completeAt == nil, sample.windowMS != nil, helperPID != nil, beforeRead >= nextAccessibilityRead {
                let labels = windowLabels(accessibility, deadline: beforeRead + 0.12)
                let observed = elapsed(since: start)
                sample.accessibilityReads += 1
                sample.longestAccessibilityReadMS = max(sample.longestAccessibilityReadMS, elapsed(since: beforeRead))
                nextAccessibilityRead = ProcessInfo.processInfo.systemUptime + 0.04
                if sample.openingAccessibilityMS == nil, labels.contains("Opening ebb. Connecting to the engine on this Mac.") {
                    sample.openingAccessibilityMS = observed
                }
                let welcome = labels.contains("Start scan")
                let dashboard = labels.contains("What is taking up space")
                guard !labels.contains("ebb could not open"), !(saved && welcome), !(!saved && dashboard)
                else { throw Failure.unexpectedWorkspace }
                if sample.workspaceAccessibilityMS == nil, saved ? dashboard : welcome {
                    sample.workspaceAccessibilityMS = observed
                }
                if saved, sample.folderMapAccessibilityMS == nil, dashboard, labels.contains("Open full folder map"),
                   labels.contains(where: { $0.hasPrefix("Fixture branch ") && $0.contains("of the map") }) {
                    sample.folderMapAccessibilityMS = observed
                }
                if sample.workspaceAccessibilityMS != nil, !saved || sample.folderMapAccessibilityMS != nil {
                    completeAt = ProcessInfo.processInfo.systemUptime
                }
            }
            RunLoop.current.run(until: .now + 0.012)
        }
        guard let helperPID, completeAt != nil, process.isRunning else { throw Failure.missingMilestone }

        finished = stop(process)
        guard finished else { throw Failure.appDidNotExit }
        guard kill(helperPID, 0) == -1, errno == ESRCH,
              !FileManager.default.fileExists(atPath: record.path) else { throw Failure.helperDidNotExit }
        let data = try JSONEncoder().encode(sample)
        print(String(decoding: data, as: UTF8.self))
    }

    private static func elapsed(since start: Double) -> Double {
        (ProcessInfo.processInfo.systemUptime - start) * 1000
    }

    private static func stop(_ process: Process) -> Bool {
        if process.isRunning {
            let app = NSRunningApplication(processIdentifier: process.processIdentifier)
            if app?.terminate() != true, process.isRunning { process.terminate() }
            let deadline = ProcessInfo.processInfo.systemUptime + 8
            while process.isRunning, ProcessInfo.processInfo.systemUptime < deadline {
                RunLoop.current.run(until: .now + 0.01)
            }
        }
        return !process.isRunning
    }

    private static func windowFrame(pid: Int32) -> [Int]? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]
        guard let bounds = windows?.first(where: {
            $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0
        })?[kCGWindowBounds as String] as? [String: Int], (bounds["Width"] ?? 0) > 600
        else { return nil }
        return ["X", "Y", "Width", "Height"].compactMap { bounds[$0] }
    }

    private static func windowLabels(_ app: AXUIElement, deadline: Double) -> Set<String> {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &result) == .success,
              let windows = result as? [AXUIElement] else { return [] }
        var labels = Set<String>()
        var pending = Array(windows.reversed())
        let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXChildrenAttribute] as CFArray
        for _ in 0..<220 {
            guard ProcessInfo.processInfo.systemUptime < deadline, let element = pending.popLast() else { break }
            var values: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, names, [], &values) == .success,
                  let attributes = values as? [Any], attributes.count == 4 else { continue }
            for value in attributes.prefix(3) {
                if let label = value as? String { labels.insert(label) }
            }
            if let children = attributes[3] as? [AXUIElement] { pending.append(contentsOf: children.reversed()) }
        }
        return labels
    }
}
