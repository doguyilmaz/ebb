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
        var idle: [ProcessObservation]?
        var minimizedIdle: [ProcessObservation]?
        var closedIdle: [ProcessObservation]?
        var reopenedResources: ProcessObservation?
        var reopenedWorkspaceMS: Double?
        var afterNavigationIdle: [ProcessObservation]?
        var cpuTimebase: CPUTimebase?
        var navigation: [NativeNavigationProbe.Observation]?
        var backgroundNavigation: [String]?
        var navigationResources: [ProcessObservation]?
        var navigationCheckpoints: [NavigationCheckpoint]?
        var appTimingMS: [String: Double]?

        mutating func recordWindow(bounds: [Int], at milliseconds: Double) {
            if windowMS == nil { windowMS = milliseconds }
            if bounds != windowFrames.last?.bounds {
                windowFrames.append(WindowObservation(ms: milliseconds, bounds: bounds))
            }
        }
    }

    private struct WindowObservation: Encodable {
        var ms: Double
        var bounds: [Int]
    }

    private struct NavigationCheckpoint: Encodable {
        let cyclesCompleted: Int
        let processes: ProcessObservation
    }

    private struct ProcessObservation: Encodable {
        let ms: Double
        let desktop: ProcessCounters
        let helper: ProcessCounters

        func matchesProcesses(in earlier: Self) -> Bool {
            desktop.startTime == earlier.desktop.startTime && helper.startTime == earlier.helper.startTime
        }
    }

    private struct CPUTimebase: Encodable {
        let numerator: UInt32
        let denominator: UInt32

        init() throws {
            var info = mach_timebase_info_data_t()
            guard mach_timebase_info(&info) == KERN_SUCCESS, info.numer > 0, info.denom > 0 else {
                throw Failure.cpuTimebaseUnavailable
            }
            numerator = info.numer
            denominator = info.denom
        }
    }

    private struct ProcessCounters: Encodable {
        let startTime: UInt64
        let cpuTicks: UInt64
        let residentBytes: UInt64
        let footprintBytes: UInt64
        let lifetimePeakFootprintBytes: UInt64
        let packageIdleWakeups: UInt64
        let interruptWakeups: UInt64
        let diskBytesRead: UInt64
        let diskBytesWritten: UInt64
        let openDescriptors: Int?
        let threadCount: Int32?

        init(pid: Int32, includeLifetimeCounts: Bool) throws {
            var usage = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard result == 0, usage.ri_proc_exit_abstime == 0 else {
                throw Failure.processCountersUnavailable(pid)
            }
            startTime = usage.ri_proc_start_abstime
            cpuTicks = usage.ri_user_time + usage.ri_system_time
            residentBytes = usage.ri_resident_size
            footprintBytes = usage.ri_phys_footprint
            lifetimePeakFootprintBytes = usage.ri_lifetime_max_phys_footprint
            packageIdleWakeups = usage.ri_pkg_idle_wkups
            interruptWakeups = usage.ri_interrupt_wkups
            diskBytesRead = usage.ri_diskio_bytesread
            diskBytesWritten = usage.ri_diskio_byteswritten
            if includeLifetimeCounts {
                var task = proc_taskinfo()
                let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
                let descriptorSize = MemoryLayout<proc_fdinfo>.stride
                var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: 512)
                let descriptorBytes = descriptors.withUnsafeMutableBytes { buffer in
                    Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, buffer.baseAddress, Int32(buffer.count)))
                }
                guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, taskSize) == taskSize,
                      descriptorBytes > 0, descriptorBytes < descriptors.count * descriptorSize,
                      descriptorBytes % descriptorSize == 0 else { throw Failure.processCountersUnavailable(pid) }
                openDescriptors = descriptorBytes / descriptorSize
                threadCount = task.pti_threadnum
            } else {
                openDescriptors = nil
                threadCount = nil
            }
        }
    }

    private enum DesktopProcess {
        case direct(Process)
        case workspace(NSRunningApplication)

        var pid: pid_t {
            switch self {
            case .direct(let process): process.processIdentifier
            case .workspace(let app): app.processIdentifier
            }
        }

        var isRunning: Bool {
            switch self {
            case .direct(let process): process.isRunning
            case .workspace(let app): !app.isTerminated
            }
        }
    }

    private enum Failure: Error {
        case usage, accessibilityUnavailable, displayUnavailable, screenLocked, helperAlreadyRunning
        case missingMilestone(String), unexpectedWorkspace, appDidNotExit, helperDidNotExit
        case cpuTimebaseUnavailable, processCountersUnavailable(Int32), processChangedDuringSampling
        case invalidAppTiming, missingAppTiming(String)
        case windowActionFailed(String), wrongWindowState(String), menuBarUnavailable, reopenedDifferentProcess
    }

    static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data("Native launch probe: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run() async throws {
        let args = CommandLine.arguments
        if args.count == 2 && args[1] == "check-foreground" {
            try checkForeground()
            return
        }
        let observeWindow = args.count == 9 && args[8] == "app-timing-window"
        let timingOnly = observeWindow || (args.count == 9 && args[8] == "app-timing-only")
        let recordAppTiming = timingOnly || (args.count == 9 && args[8] == "app-timing")
        let duplicatePointer = args.count == 9 && args[8] == "duplicates-pointer"
        let duplicateNavigation = duplicatePointer || (args.count == 9 && args[8] == "duplicates")
        let backgroundNavigation = args.count == 9 && args[8] == "duplicates-resources"
        let scrollList = args.count == 9 && args[8] == "browse-list-scroll"
        let browseList = scrollList || (args.count == 9 && args[8] == "browse-list")
        let pointerNavigation = args.count == 9 && args[8] == "browse-pointer"
        let libraryTabs = args.count == 9 && args[8] == "apps-library-tabs"
        let appsPointer = libraryTabs || (args.count == 9 && args[8] == "apps-pointer")
        let appsPages = appsPointer || (args.count == 9 && args[8] == "apps-pages")
        let reviewPages = args.count == 9 && args[8] == "review-pages"
        let windowIdle = args.count == 9 && args[8] == "window-idle"
        guard ((6...8).contains(args.count) || recordAppTiming || duplicateNavigation || backgroundNavigation || pointerNavigation || browseList || reviewPages || appsPages || windowIdle),
              let port = Int(args[3]), (1...65535).contains(port), ["empty", "saved"].contains(args[4]),
              let idleSeconds = args.count >= 7 ? Int(args[6]) : 0, idleSeconds >= 0,
              let navigationCycles = args.count >= 8 ? Int(args[7]) : 0, (0...20).contains(navigationCycles),
              !(duplicateNavigation || backgroundNavigation || pointerNavigation || browseList || reviewPages || appsPages) || navigationCycles > 0,
              !windowIdle || (idleSeconds > 0 && navigationCycles == 0 && args[4] == "saved"),
              navigationCycles == 0 || (!recordAppTiming && args[4] == "saved")
        else { throw Failure.usage }
        if observeWindow { try checkDisplay() }
        if !timingOnly { try checkForeground() }

        let app = URL(fileURLWithPath: args[1], isDirectory: true)
        let home = URL(fileURLWithPath: args[2], isDirectory: true)
        let record = home.appendingPathComponent(".local/state/ebb/server.json")
        guard !FileManager.default.fileExists(atPath: record.path) else { throw Failure.helperAlreadyRunning }

        var arguments = ["-ApplePersistenceIgnoreState", "YES"]
        if browseList { arguments += ["-explore.mode", "List"] }
        if windowIdle { arguments += ["-showMenuBar", "YES"] }
        let environment = ProcessInfo.processInfo.environment.merging([
            "EBB_HOME": home.path, "EBB_SANDBOX": "1", "EBB_PORT": String(port), "TMPDIR": args[5],
            "EBB_STARTUP_TIMING": recordAppTiming ? "1" : "0"
        ]) { _, value in value }
        let saved = args[4] == "saved"
        let appOutput = recordAppTiming ? Pipe() : nil
        let start = ProcessInfo.processInfo.systemUptime
        let process: DesktopProcess
        if navigationCycles > 0 || windowIdle {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.arguments = arguments
            configuration.environment = environment
            configuration.createsNewApplicationInstance = true
            configuration.addsToRecentItems = false
            configuration.activates = !backgroundNavigation
            let runningApp = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
            process = .workspace(runningApp)
        } else {
            let direct = Process()
            direct.executableURL = app.appendingPathComponent("Contents/MacOS/EbbDesktop")
            direct.arguments = arguments
            direct.environment = environment
            direct.standardInput = FileHandle.nullDevice
            direct.standardOutput = appOutput.map { $0 as Any } ?? FileHandle.standardError
            try direct.run()
            process = .direct(direct)
        }
        var finished = false
        defer { if !finished { _ = stop(process) } }

        let accessibility = timingOnly ? nil : AXUIElementCreateApplication(process.pid)
        if let accessibility { AXUIElementSetMessagingTimeout(accessibility, 0.1) }
        let deadline = start + 12
        var nextAccessibilityRead = start
        var sample = Sample()
        var helperPID: Int32?
        var completeAt: Double?
        if timingOnly {
            // Let the app report its milestones without requesting Accessibility during startup.
            if observeWindow {
                let observeUntil = ProcessInfo.processInfo.systemUptime + 3
                while process.isRunning, ProcessInfo.processInfo.systemUptime < observeUntil {
                    if let bounds = windowFrame(pid: process.pid) {
                        sample.recordWindow(bounds: bounds, at: elapsed(since: start))
                    }
                    try await Task.sleep(for: .milliseconds(12))
                }
                guard sample.windowMS != nil else { throw Failure.missingMilestone("on-screen workspace window") }
            } else {
                try await Task.sleep(for: .seconds(3))
            }
            while process.isRunning, ProcessInfo.processInfo.systemUptime < deadline {
                if let pid = recordedHelper(at: record, port: port) {
                    helperPID = pid
                    completeAt = ProcessInfo.processInfo.systemUptime
                    break
                }
                try await Task.sleep(for: .milliseconds(30))
            }
        }
        while let accessibility, process.isRunning, ProcessInfo.processInfo.systemUptime < deadline {
            if helperPID == nil, let pid = recordedHelper(at: record, port: port) {
                helperPID = pid
                sample.helperRecordMS = elapsed(since: start)
            }
            if let frame = windowFrame(pid: process.pid) {
                sample.recordWindow(bounds: frame, at: elapsed(since: start))
            }
            let beforeRead = ProcessInfo.processInfo.systemUptime
            if let completeAt, beforeRead >= completeAt + 0.16 { break }
            if completeAt == nil, (backgroundNavigation || sample.windowMS != nil),
               helperPID != nil, beforeRead >= nextAccessibilityRead {
                // The saved Storage map may contain 250 regions ahead of its
                // companion list. Give readiness its own bounded scan budget.
                let labels = windowLabels(accessibility, deadline: beforeRead + 0.35, maxNodes: 512)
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
            try await Task.sleep(for: .milliseconds(12))
        }
        guard let helperPID, process.isRunning, timingOnly || completeAt != nil else {
            let diagnostic = "running=\(process.isRunning) window=\(sample.windowMS != nil) helper=\(helperPID != nil) "
                + "workspace=\(sample.workspaceAccessibilityMS != nil) folderMap=\(sample.folderMapAccessibilityMS != nil) "
                + "accessibilityReads=\(sample.accessibilityReads)"
            throw Failure.missingMilestone(diagnostic)
        }
        if idleSeconds > 0, let completeAt {
            sample.cpuTimebase = try CPUTimebase()
            if windowIdle, let accessibility {
                try await expectWorkspace(.visible, process: process, accessibility: accessibility)
            }
            sample.idle = try sampleIdle(process, helperPID: helperPID, startAt: completeAt + 3,
                                         seconds: idleSeconds, launchAt: start,
                                         includeLifetimeCounts: windowIdle || navigationCycles > 0)
        }
        if windowIdle, let accessibility, let visible = sample.idle?.first {
            try await expectWorkspace(.visible, process: process, accessibility: accessibility)
            try pressWindowButton(kAXMinimizeButtonAttribute, in: accessibility)
            sample.minimizedIdle = try await sampleWindowIdle(.minimized, process: process, accessibility: accessibility,
                                                              helperPID: helperPID, seconds: idleSeconds, start: start)
            guard let minimized = workspaceWindows(accessibility)?.first,
                  AXUIElementSetAttributeValue(minimized, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success
            else { throw Failure.windowActionFailed("restore minimized workspace") }
            try await expectWorkspace(.visible, process: process, accessibility: accessibility)
            try pressWindowButton(kAXCloseButtonAttribute, in: accessibility)
            sample.closedIdle = try await sampleWindowIdle(.closed, process: process, accessibility: accessibility,
                                                           helperPID: helperPID, seconds: idleSeconds, start: start)
            let reopenAt = ProcessInfo.processInfo.systemUptime
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.addsToRecentItems = false
            let reopened = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
            guard reopened.processIdentifier == process.pid else { throw Failure.reopenedDifferentProcess }
            try await expectWorkspace(.visible, process: process, accessibility: accessibility, requiresSavedMap: true)
            sample.reopenedWorkspaceMS = elapsed(since: reopenAt)
            let reopenedResources = try observeProcesses(process, helperPID: helperPID, launchAt: start, includeLifetimeCounts: true)
            guard reopenedResources.matchesProcesses(in: visible),
                  sample.minimizedIdle?.first?.matchesProcesses(in: visible) == true,
                  sample.closedIdle?.first?.matchesProcesses(in: visible) == true
            else { throw Failure.processChangedDuringSampling }
            sample.reopenedResources = reopenedResources
        }
        if navigationCycles > 0 {
            let route: NativeNavigationProbe.Route
            if pointerNavigation {
                route = .browsePointer(root: home.appendingPathComponent("Launch fixture").path)
            } else if browseList {
                route = .browseList(scroll: scrollList)
            } else if appsPages {
                route = .appsPages(pointer: appsPointer, staysInApps: libraryTabs)
            } else if reviewPages {
                route = .reviewPages
            } else {
                route = duplicateNavigation ? .duplicates(pointer: duplicatePointer) : .browse
            }
            if sample.cpuTimebase == nil { sample.cpuTimebase = try CPUTimebase() }
            let beforeNavigation = try observeProcesses(process, helperPID: helperPID, launchAt: start, includeLifetimeCounts: true)
            if let idle = sample.idle?.first, !beforeNavigation.matchesProcesses(in: idle) {
                throw Failure.processChangedDuringSampling
            }
            var checkpoints: [NavigationCheckpoint] = []
            func recordCheckpoint(_ cycle: Int) throws {
                let processes = try observeProcesses(process, helperPID: helperPID, launchAt: start, includeLifetimeCounts: true)
                guard processes.matchesProcesses(in: beforeNavigation) else { throw Failure.processChangedDuringSampling }
                checkpoints.append(NavigationCheckpoint(cyclesCompleted: cycle, processes: processes))
            }
            if backgroundNavigation {
                sample.backgroundNavigation = try await NativeNavigationProbe.walkDuplicatePreviews(
                    pid: process.pid, cycles: navigationCycles, cycleCompleted: recordCheckpoint)
            } else {
                sample.navigation = try await NativeNavigationProbe.measure(
                    pid: process.pid, cycles: navigationCycles, route: route, cycleCompleted: recordCheckpoint)
            }
            let afterNavigation = try observeProcesses(process, helperPID: helperPID, launchAt: start, includeLifetimeCounts: true)
            guard afterNavigation.matchesProcesses(in: beforeNavigation) else { throw Failure.processChangedDuringSampling }
            sample.navigationResources = [beforeNavigation, afterNavigation]
            sample.navigationCheckpoints = checkpoints
            if let before = sample.idle?.first {
                let after = try sampleIdle(process, helperPID: helperPID,
                                           startAt: ProcessInfo.processInfo.systemUptime + 3,
                                           seconds: idleSeconds, launchAt: start, includeLifetimeCounts: true)
                guard let first = after.first, first.matchesProcesses(in: before)
                else { throw Failure.processChangedDuringSampling }
                sample.afterNavigationIdle = after
            }
        }

        finished = stop(process)
        guard finished else { throw Failure.appDidNotExit }
        guard kill(helperPID, 0) == -1, errno == ESRCH,
              !FileManager.default.fileExists(atPath: record.path) else { throw Failure.helperDidNotExit }
        if let appOutput {
            let timings = try appTiming(try appOutput.fileHandleForReading.readToEnd() ?? Data(),
                                        startedAt: start, saved: saved)
            if timingOnly, let first = sample.idle?.first {
                let milestone = saved ? "folderMapAppeared" : "workspaceAppeared"
                guard let readyAt = timings[milestone], first.ms >= readyAt + 3_000 else { throw Failure.invalidAppTiming }
            }
            sample.appTimingMS = timings
        }
        let data = try JSONEncoder().encode(sample)
        print(String(decoding: data, as: UTF8.self))
    }

    private static func checkForeground() throws {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if session?["CGSSessionScreenIsLocked"] as? Bool == true { throw Failure.screenLocked }
        try checkDisplay()
        guard AXIsProcessTrusted() else { throw Failure.accessibilityUnavailable }
    }

    private static func checkDisplay() throws {
        let display = CGMainDisplayID()
        guard !NSScreen.screens.isEmpty, CGDisplayIsActive(display) != 0, CGDisplayIsAsleep(display) == 0
        else { throw Failure.displayUnavailable }
    }

    private static func recordedHelper(at record: URL, port: Int) -> Int32? {
        guard let data = try? Data(contentsOf: record),
              let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              value["port"] as? Int == port, let pid = value["pid"] as? Int32, pid > 1 else { return nil }
        return pid
    }

    private static func appTiming(_ data: Data, startedAt: Double, saved: Bool) throws -> [String: Double] {
        var timings: [String: Double] = [:]
        let stoppedAt = ProcessInfo.processInfo.systemUptime
        for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
            guard line.hasPrefix("ebb-startup ") else { continue }
            let fields = line.split(separator: " ")
            guard fields.count == 3, let uptime = Double(fields[2]),
                  uptime >= startedAt, uptime <= stoppedAt, timings[String(fields[1])] == nil
            else { throw Failure.invalidAppTiming }
            timings[String(fields[1])] = (uptime - startedAt) * 1000
        }
        let entry = timings["entryPoint"] == nil ? [] : ["entryPoint"]
        let ordered = entry + ["appInitialized", "connectionStarted", "engineConnected", "statusDecoded", "connectionReady", "workspaceAppeared"]
        func validateOrder(_ milestones: [String]) throws {
            var previous = 0.0
            for milestone in milestones {
                guard let time = timings[milestone] else { throw Failure.missingAppTiming(milestone) }
                guard time >= previous else { throw Failure.invalidAppTiming }
                previous = time
            }
        }
        let mapRead = ["overviewReadsStarted", "folderMapReceived", "folderMapReady"]
        if saved {
            try validateOrder(ordered)
            if mapRead.contains(where: { timings[$0] != nil }) {
                try validateOrder(["connectionReady"] + mapRead + ["folderMapAppeared"])
            } else {
                try validateOrder(ordered + ["folderMapAppeared"])
            }
        } else {
            try validateOrder(ordered)
            guard (mapRead + ["folderMapAppeared"]).allSatisfy({ timings[$0] == nil }) else { throw Failure.invalidAppTiming }
        }
        return timings
    }

    private static func observeProcesses(_ process: DesktopProcess, helperPID: Int32, launchAt: Double,
                                         includeLifetimeCounts: Bool = false) throws -> ProcessObservation {
        guard process.isRunning else { throw Failure.processChangedDuringSampling }
        return ProcessObservation(ms: elapsed(since: launchAt),
                                  desktop: try ProcessCounters(pid: process.pid, includeLifetimeCounts: includeLifetimeCounts),
                                  helper: try ProcessCounters(pid: helperPID, includeLifetimeCounts: includeLifetimeCounts))
    }

    private enum WorkspaceState: String { case visible, minimized, closed }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func workspaceWindows(_ app: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        if result == .noValue { return [] }
        return result == .success ? value as? [AXUIElement] : nil
    }

    private static func pressWindowButton(_ name: String, in app: AXUIElement) throws {
        guard let window = workspaceWindows(app)?.first, let button = attribute(window, name), CFGetTypeID(button) == AXUIElementGetTypeID(),
              AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) == .success
        else { throw Failure.windowActionFailed(name) }
    }

    private static func expectWorkspace(_ expected: WorkspaceState, process: DesktopProcess, accessibility: AXUIElement,
                                        requiresSavedMap: Bool = false) async throws {
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while process.isRunning, ProcessInfo.processInfo.systemUptime < deadline {
            try checkDisplay()
            let windows = workspaceWindows(accessibility)
            let minimized = windows?.first.flatMap { attribute($0, kAXMinimizedAttribute) as? Bool }
            let onScreen = windowFrame(pid: process.pid) != nil
            let correct = switch expected {
            case .visible: minimized == false && onScreen
            case .minimized: minimized == true && !onScreen
            case .closed: windows?.isEmpty == true && !onScreen
            }
            if correct {
                if !requiresSavedMap { return }
                let labels = windowLabels(accessibility, deadline: ProcessInfo.processInfo.systemUptime + 0.12)
                if labels.contains("What is taking up space"), labels.contains("Open full folder map") { return }
            }
            try await Task.sleep(for: .milliseconds(80))
        }
        throw Failure.wrongWindowState(expected.rawValue)
    }

    private static func sampleWindowIdle(_ state: WorkspaceState, process: DesktopProcess, accessibility: AXUIElement,
                                         helperPID: Int32, seconds: Int, start: Double) async throws -> [ProcessObservation] {
        try await expectWorkspace(state, process: process, accessibility: accessibility)
        guard let bar = attribute(accessibility, kAXExtrasMenuBarAttribute as String), CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let items = attribute(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement], !items.isEmpty
        else { throw Failure.menuBarUnavailable }
        let samples = try sampleIdle(process, helperPID: helperPID, startAt: ProcessInfo.processInfo.systemUptime + 3,
                                     seconds: seconds, launchAt: start, includeLifetimeCounts: true)
        try await expectWorkspace(state, process: process, accessibility: accessibility)
        return samples
    }

    private static func sampleIdle(_ process: DesktopProcess, helperPID: Int32, startAt: Double,
                                   seconds: Int, launchAt: Double, includeLifetimeCounts: Bool = false) throws -> [ProcessObservation] {
        var observations: [ProcessObservation] = []
        for offset in 0...seconds {
            let nextSample = startAt + Double(offset)
            while process.isRunning, ProcessInfo.processInfo.systemUptime < nextSample {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: min(0.1, nextSample - ProcessInfo.processInfo.systemUptime)))
            }
            let observation = try observeProcesses(process, helperPID: helperPID, launchAt: launchAt,
                                                   includeLifetimeCounts: includeLifetimeCounts)
            if let first = observations.first, !observation.matchesProcesses(in: first) {
                throw Failure.processChangedDuringSampling
            }
            observations.append(observation)
        }
        return observations
    }

    private static func elapsed(since start: Double) -> Double {
        (ProcessInfo.processInfo.systemUptime - start) * 1000
    }

    private static func stop(_ process: DesktopProcess) -> Bool {
        if process.isRunning {
            let app = NSRunningApplication(processIdentifier: process.pid)
            if app?.terminate() != true, case .direct(let direct) = process, direct.isRunning { direct.terminate() }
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

    static func windowLabels(_ app: AXUIElement, deadline: Double, maxNodes: Int = 220, skipTableRows: Bool = false) -> Set<String> {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &result) == .success,
              let windows = result as? [AXUIElement] else { return [] }
        var labels = Set<String>()
        var pending = Array(windows.reversed())
        let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXChildrenAttribute] as CFArray
        for _ in 0..<maxNodes {
            guard ProcessInfo.processInfo.systemUptime < deadline, let element = pending.popLast() else { break }
            if skipTableRows {
                // Asking for AXChildren on a large table can materialize offscreen rows during measurement.
                var role: CFTypeRef?
                if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
                   role as? String == kAXTableRole { continue }
            }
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
