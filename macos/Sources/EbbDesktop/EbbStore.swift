import AppKit
import Combine
import EbbCore
import EbbRuntime
import Foundation

@MainActor
final class EbbStore: ObservableObject {
    weak var workspaceWindow: NSWindow?
    @Published var connection: EbbConnection = .opening
    @Published var section: SidebarSection = .overview {
        didSet {
            guard oldValue != section else { return }
            expandedChart = nil
            cancelPageLoad()
            if section != .explore { pendingFolderPath = nil }
            if section != .apps { appsState.pendingURL = nil }
        }
    }
    @Published var expandedChart: WorkspaceChart?
    @Published var status: Status?
    @Published var volume: StorageBreakdown?
    @Published var findings: [FindingView] = []
    @Published var reclaimable: UInt64 = 0
    @Published var children: [FileItem] = []
    @Published var overviewSlice: DiskSlice?
    @Published var path = ""
    @Published var pendingFolderPath: String?
    @Published var apps: [InstalledApp] = []
    @Published var supportsAppRemovalSelection = false
    @Published var duplicates: DuplicatesState?
    @Published var history: [Meta] = []
    @Published var operations: [EbbCore.Operation] = []
    @Published var pendingPlans: [Plan] = []
    @Published var settings: EbbCore.Settings?
    let liveScan = LiveScanState()
    let liveOperations = LiveOperationState()
    var progress: EbbCore.Progress? {
        get { liveScan.progress }
        set { liveScan.progress = newValue }
    }
    @Published var selectedFindings: Set<String> = []
    @Published var selectedPaths: Set<String> = []
    @Published var busyAction: String?
    let exploreState = ExploreState()
    let findingsState = FindingsState()
    let appsState: InstalledAppsState
    let backgroundItemsState = BackgroundItemsState()
    let historyState = HistoryState()
    let preferencesState = PreferencesState()
    let duplicateChoices = DuplicateChoices()
    @Published var reviewPlan: Plan?
    @Published var reviewOnly = false
    @Published var cleaning = false
    @Published var loading = false
    @Published var error: String?
    @Published var eventWarning: String?
    @Published var slice: DiskSlice?
    @Published var ages: AgeDistribution?
    @Published var latestDiff: DiffResponse?
    @Published var presets: [CleanupPreset] = []
    @Published var sources: SourceGraph?
    @Published var packages: PackageInventory?
    @Published var findingCategory: String?
    @Published var showCommands = false
    @Published var showHelp = false
    @Published var resultsRevision = 0
    private let launcher = EngineLauncher()
    private var eventsTask: Task<Void, Never>?
    private var pollingTask: Task<Void, Never>?
    let pages = PageLoadState()
    private var refreshing = false
    private var refreshAgain = false

    init(appsState: InstalledAppsState? = nil) { self.appsState = appsState ?? InstalledAppsState() }

    var client: EbbClient? {
        if case .ready(let client) = connection { return client }
        return nil
    }

    var scanRunning: Bool { status?.scan.running == true || progress != nil }
    var duplicateRunning: Bool { duplicates?.running == true }
    var working: Bool { scanRunning || duplicateRunning || cleaning || busyAction != nil }

    func connect() async {
        guard client == nil else { return }
        connection = .opening
        do {
            let client = try await launcher.connect()
            let initial: Status = try await client.get("/status")
            accept(initial)
            connection = .ready(client)
            let pending: PendingPlans = try await client.get("/plans")
            pendingPlans = pending.plans
            observe(client)
        } catch is CancellationError {
            await launcher.stop()
        } catch {
            if Task.isCancelled {
                await launcher.stop()
                return
            }
            connection = .failed(error.localizedDescription)
        }
    }

    func stop() async {
        eventsTask?.cancel()
        pollingTask?.cancel()
        pages.task?.cancel()
        await launcher.stop()
    }

    func refresh() async {
        guard let client else { return }
        if refreshing { refreshAgain = true; return }
        refreshing = true
        defer { refreshing = false }
        repeat {
            refreshAgain = false
            do {
                async let current: Status = client.get("/status")
                async let pending: PendingPlans = client.get("/plans")
                let values = try await (current, pending)
                accept(values.0)
                if pendingPlans != values.1.plans { pendingPlans = values.1.plans }
                if duplicateRunning { duplicates = try await client.get("/duplicates") }
                await load(force: true)
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        } while refreshAgain && !Task.isCancelled
    }

    func loadSettings() async {
        guard let client else { return }
        do { settings = try await client.get("/settings") }
        catch { self.error = error.localizedDescription }
    }

    func scan(root: String? = nil, full: Bool = true) async {
        guard let client, !working else { return }
        busyAction = "Starting scan…"
        let location = root ?? status?.defaultRoot ?? "/System/Volumes/Data"
        let previous = status?.last
        liveScan.stopped = false
        liveScan.stopRequested = false
        liveScan.command = .starting(full ? .full : .changes, root: location)
        defer { busyAction = nil; liveScan.command = .idle }
        do {
            let _: ScanState = try await client.post("/scans", body: ScanRequest(root: location, full: full))
            let current: Status = try await client.get("/status")
            await reconcile(current)
            if full, !current.scan.running, current.last == previous, (current.scan.error ?? "").isEmpty {
                error = "The engine did not confirm a new scan. Reconnect and try again."
            }
        } catch { self.error = error.localizedDescription }
    }

    func stopScan() async {
        guard let client, busyAction == nil else { return }
        busyAction = "Stopping scan…"
        liveScan.command = .stopping
        defer { busyAction = nil; liveScan.command = .idle }
        do {
            let _: ScanState = try await client.delete("/scans/current")
            liveScan.stopRequested = true
            await refresh()
        } catch { self.error = error.localizedDescription }
    }

    func browseForScan() async {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = false
        picker.prompt = "Scan folder"
        guard await picker.begin() == .OK, let url = picker.url else { return }
        await scan(root: url.path)
    }

    func openFolder(_ path: String) async {
        let alreadyExploring = section == .explore
        pendingFolderPath = path
        section = .explore
        if alreadyExploring { await load() }
    }

    func plan(_ request: PlanRequest) async {
        guard let client, !working else { return }
        busyAction = "Preparing cleanup…"
        defer { busyAction = nil }
        do {
            if request.appPaths != nil {
                let health: Health = try await client.get("/health")
                supportsAppRemovalSelection = health.capabilities?.contains("selective-app-removal-v1") == true
                guard supportsAppRemovalSelection else {
                    error = "App removal needs the updated ebb engine. Restart older ebb apps or the background service, then refresh."
                    return
                }
            }
            reviewOnly = false
            reviewPlan = try await client.post("/plans", body: request)
        } catch { self.error = error.localizedDescription }
    }

    func reviewExternal(_ plan: Plan) {
        reviewOnly = true
        reviewPlan = plan
    }

    func execute(_ plan: Plan, approveOnly: Bool) async throws -> PlanResult? {
        guard let client else { throw URLError(.notConnectedToInternet) }
        cleaning = true
        liveOperations.cleanup = nil
        defer { cleaning = false }
        let _: Plan = try await client.post("/plans/\(plan.id)/approve")
        if approveOnly {
            await refresh()
            return nil
        }
        let result: PlanResult = try await client.post("/plans/\(plan.id)/execute")
        selectedFindings.removeAll()
        selectedPaths.removeAll()
        invalidateResults()
        await refresh()
        return result
    }

    func findDuplicates(minSize: UInt64) async {
        guard let client, !working else { return }
        busyAction = "Starting duplicate search…"
        liveOperations.duplicates = nil
        defer { busyAction = nil }
        do {
            duplicates = try await client.post("/duplicates", body: DuplicatesRequest(minSize: minSize))
        } catch { self.error = error.localizedDescription }
    }

    func stopDuplicates() async {
        guard let client, busyAction == nil else { return }
        busyAction = "Stopping duplicate search…"
        defer { busyAction = nil }
        do { duplicates = try await client.delete("/duplicates/current") }
        catch { self.error = error.localizedDescription }
    }

    func undo(_ operation: EbbCore.Operation) async {
        guard let client, !working else { return }
        busyAction = "Restoring files…"
        defer { busyAction = nil }
        do {
            let _: EmptyResponse = try await client.post("/ops/\(operation.id)/undo")
            invalidateResults()
            await refresh()
        } catch { self.error = error.localizedDescription }
    }

    @discardableResult
    func saveSettings(_ settings: EbbCore.Settings) async -> Bool {
        guard let client else { return false }
        do {
            self.settings = try await client.post("/settings", body: settings)
            return true
        } catch { self.error = error.localizedDescription; return false }
    }

    func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    private func observe(_ client: EbbClient) {
        eventsTask?.cancel()
        pollingTask?.cancel()
        eventsTask = Task {
            for attempt in 0..<5 {
                do {
                    let events = try await client.events()
                    eventWarning = nil
                    for try await event in events {
                        try Task.checkCancellation()
                        try await receive(event)

                    }
                } catch is CancellationError {
                    return
                } catch {
                    if Task.isCancelled { return }
                    eventWarning = "Live updates disconnected. Reconnecting…"
                }
                do { try await Task.sleep(nanoseconds: UInt64(1 << attempt) * 1_000_000_000) }
                catch { return }
            }
            eventWarning = "Live updates are unavailable. Reconnect to restore them."
        }
        pollingTask = Task {
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 10_000_000_000)
                    await reconcile(try await client.get("/status"))
                    if duplicateRunning { duplicates = try await client.get("/duplicates") }
                } catch is CancellationError { return }
                catch { eventWarning = "ebb is not answering. Reconnect to try again." }
            }
        }
    }

    func reconnect() async {
        eventsTask?.cancel()
        pollingTask?.cancel()
        pages.task?.cancel()
        connection = .opening
        await connect()
    }

    func togglePath(_ path: String) {
        if selectedPaths.contains(path) { selectedPaths.remove(path) } else { selectedPaths.insert(path) }
    }

    func reviewSelection() async {
        await plan(.init(findingIds: selectedFindings.sorted(), paths: selectedPaths.sorted(), source: "ui"))
    }


}
