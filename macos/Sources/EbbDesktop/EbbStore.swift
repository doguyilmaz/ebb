import AppKit
import Combine
import EbbCore
import EbbRuntime
import Foundation

@MainActor
final class EbbStore: ObservableObject {
    weak var workspaceWindow: NSWindow?
    lazy var serviceSettings = ServiceSettingsService.live
    @Published var connection: EbbConnection = .opening {
        didSet {
            capacityState.invalidate()
            if case .ready(let oldClient) = oldValue, oldClient !== client {
                appRemovalHistoryPlanID = nil
                previousDashboard = nil
                historyState.clearComparison()
                paletteSearch.retireConnection()
                unmountedScanVolumes.removeAll()
                resetSavedLocationCheck()
                exploreState.detailTarget = nil
                exploreState.mapHover.configure(nil)
                exploreState.invalidateLargeFiles()
                exploreState.invalidateDirectory()
                duplicateChoices.resetResultChoices()
                folderDuplicateSearch.cancel(clear: true)
                imageSearch.cancel(clear: true)
                imageChoices.reset()
                pdfSearch.cancel(clear: true)
                pdfChoices.reset()
            }
        }
    }
    @Published var section: SidebarSection = .overview {
        didSet {
            guard oldValue != section else { return }
            if oldValue == .activity { appRemovalHistoryPlanID = nil }
            workspaceVisit = UUID()
            expandedChart = nil
            if exploreState.detailTarget != nil { exploreState.detailTarget = nil }
            if section != .explore {
                exploreState.cancelDirectoryEntryRead()
                exploreState.mapFocusRequest = nil
            }
            cancelPageLoad()
            if section != .explore { pendingFolderPath = nil }
            if oldValue == .explore || section == .explore { updateBrowseHover() }
            if section == .apps {
                startInspectionOnAppsPageEntry()
            } else if oldValue == .apps || appInspection.phase.path != nil || appsState.pendingURL != nil {
                appsState.pendingURL = nil
                appInspection.cancel()
            }
            if section != .maintenance { maintenanceState.cancelFolderReview() }
            brewState.cancelReview()
            backgroundItemsState.cancelReview()
            updateDisplayedSection()
        }
    }
    private(set) var workspaceVisit = UUID()
    @Published private(set) var displayedSection: SidebarSection = .overview
    var sectionHoldNanoseconds: UInt64 = 300_000_000
    var connectionPollNanoseconds: UInt64 = 10_000_000_000
    var sectionHoldTask: Task<Void, Never>?

    func setDisplayedSection(_ target: SidebarSection) {
        guard displayedSection != target else { return }
        if displayedSection == .overview { previousDashboard = nil }
        if target == .history && !history.isEmpty {
            historyState.reconcile(in: history, preferred: status?.last)
        }
        displayedSection = target
    }
    @Published var expandedChart: WorkspaceChart? {
        willSet {
            guard expandedChart != newValue else { return }
            if section == .explore && (newValue == .explorer || expandedChart == .explorer && newValue == nil) {
                // Capture the branch before publication retires the outgoing map's hover lease.
                exploreState.mapFocusRequest = .init(expanded: newValue == .explorer, path: browsePath,
                    revision: resultsRevision, highlight: exploreState.mapHover.current?.item)
            } else {
                exploreState.mapFocusRequest = nil
            }
        }
    }
    @Published var status: Status? {
        didSet { if oldValue?.last != status?.last { paletteSearch.retireFileResults() } }
    }
    @Published var volume: StorageBreakdown?
    let capacityState = DiskCapacityState()
    @Published var findings: [FindingView] = []
    @Published var reclaimable: UInt64 = 0
    @Published var overviewSlice: DiskSlice?
    @Published var overviewReads: [OverviewReadPart: OverviewReadPhase] = [:]
    var previousDashboard: StorageDashboardReading?
    @Published var path = "" {
        didSet {
            if slice?.root == nil, !FilePathKey.matches(oldValue, path) { updateBrowseHover() }
        }
    }
    @Published var pendingFolderPath: String? {
        didSet {
            if slice?.root == nil, path.isEmpty, !FilePathKey.matches(oldValue, pendingFolderPath) { updateBrowseHover() }
        }
    }
    @Published var apps: [InstalledApp] = [] {
        didSet { appsState.replaceInventory(apps) }
    }
    @Published var supportsAppRemovalSelection = false
    @Published var supportsVerifiedDuplicateRemoval = false
    var engineCapabilities: Set<String> = []
    @Published var staleDuplicateResultTime: String?
    @Published var duplicates: DuplicatesState? {
        didSet {
            if duplicateChoices.independentFolder == nil, oldValue?.result != duplicates?.result {
                duplicateChoices.resetResultChoices(for: duplicates?.result, replacing: oldValue?.result)
            }
        }
    }
    @Published var history: [Meta] = []
    let operationHistory = OperationHistoryState()
    var operations: [EbbCore.Operation] {
        get { operationHistory.operations }
        set { operationHistory.operations = newValue }
    }
    @Published var reviews: [PendingReview] = [] {
        didSet {
            if let id = savedSelectionReview?.review.id, !reviews.contains(where: { $0.id == id && $0.state == "review" && !$0.plan.approved }) {
                savedSelectionReview = nil
            }
        }
    }
    var savedSelectionReview: (context: SavedSelectionContext, review: PendingReview, expires: Date)?
    var rejectedPreparedReviews: [String: Date] = [:]
    @Published var supportsReviewLifecycle = false
    @Published var showReviews = false
    @Published var reviewQueuePhase: ReviewQueuePhase = .unloaded
    @Published var reviewQueueActionError: String?
    var reviewQueueError: String? {
        get { reviewQueueActionError ?? reviewQueuePhase.error }
        set { reviewQueueActionError = newValue }
    }
    var reviewAfterPopover: PendingReview?
    weak var reviewQueueOwner: NSWindow?
    @Published var settings: EbbCore.Settings?
    let liveScan = LiveScanState()
    let scanDetailsPresentation = ScanDetailsPresentation()
    let liveOperations = LiveOperationState()
    var progress: EbbCore.Progress? {
        get { liveScan.progress }
        set { liveScan.progress = newValue }
    }
    private(set) var cleanupSelectionRevision: UInt64 = 0
    @Published var selectedFindings: Set<String> = [] {
        didSet {
            if selectedFindings != oldValue {
                cleanupSelectionRevision &+= 1
                savedSelectionReview = nil
            }
        }
    }
    @Published var selectedPaths: FilePathSet = [] {
        didSet {
            if selectedPaths != oldValue {
                cleanupSelectionRevision &+= 1
                savedSelectionReview = nil
            }
        }
    }
    @Published var busyAction: String?
    @Published var cleanupReviewPreparation: CleanupReviewPreparation?
    let exploreState = ExploreState()
    let findingsState = FindingsState()
    let appsState: InstalledAppsState
    let appInspection = AppInspectionState()
    let removedApps: RemovedAppsState
    let observationReadiness = AppObservationReadiness()
    var observationActivitySubscriptions: Set<AnyCancellable> = []
    static let appWatchLaunchPreference = "watchRemovedAppsOnLaunch"
    let appObservationDefaults: UserDefaults?
    @Published var watchesRemovedApps: Bool
    let backgroundItemsState: BackgroundItemsState
    let maintenanceState: MaintenanceState
    let brewState: BrewState
    let appUpdates: AppUpdatesState
    private var backgroundChanges: AnyCancellable?
    private var brewChanges: AnyCancellable?
    private var appInspectionChanges: AnyCancellable?
    private var removedAppsChanges: AnyCancellable?
    let historyState = HistoryState()
    let packageBrowser = PackageBrowserState()
    let sourceFlowState = SourceFlowState()
    let preferencesState = PreferencesState()
    let duplicateChoices = DuplicateChoices()
    let folderDuplicateSearch = FolderDuplicateSearch()
    @Published var duplicateMode: DuplicateMode = .exact
    let imageChoices = ImageSearchChoices()
    let imageSearch: ImageSearch
    let pdfChoices = ImageSearchChoices()
    let pdfSearch = ImageSearch()
    private var imageSearchChanges: AnyCancellable?
    private var folderDuplicateChanges: AnyCancellable?
    @Published var reviewPlan: Plan? {
        didSet { if oldValue?.id != reviewPlan?.id { disconnectedFolderReview = nil } }
    }
    @Published var disconnectedFolderReview: Plan.ID?
    @Published var reviewOnly = false
    @Published var cleaning = false
    @Published var loading = false
    @Published var error: String?
    @Published var statusUnavailable = false
    @Published var updatesWarning: String?
    var statusRevision: UInt64 = 0
    var eventWarning: String? {
        if statusUnavailable { return "Can’t reach the scan engine. Reconnect to check its status." }
        return updatesWarning
    }
    @Published var slice: DiskSlice? {
        didSet {
            browseSliceRevision = resultsRevision
            updateBrowseHover()
        }
    }
    private(set) var browseSliceRevision = 0
    @Published var ages: AgeDistribution?
    @Published var latestDiff: DiffResponse?
    @Published var overviewComparisonAttempt = UUID()
    @Published var presets: [CleanupPreset] = []
    @Published var sources: SourceGraph? { didSet { sourceFlowState.replace(sources) } }
    @Published var packages: PackageInventory? { didSet { packageBrowser.replace(packages) } }
    @Published var sourcePhase: InsightsReadPhase = .unloaded
    @Published var packagePhase: InsightsReadPhase = .unloaded
    @Published var findingCategory: String?
    @Published var showCommands = false {
        didSet { if !showCommands { commandSearchGroup = nil } }
    }
    let paletteSearch = PaletteSearchState()
    var commandSearchGroup: QuickActionGroup?
    weak var commandSearchOwner: NSWindow?
    var pendingPaletteDestination: PaletteDestination?
    @Published var showHelp = false
    @Published var showServiceSettings = false
    var serviceUpdateRequested = false
    var appVersion = OutdatedEngine.appVersion
    @Published var showStoragePicker = false
    var pendingStorageAction: StoragePickerAction?
    weak var reviewLocationOwner: EbbClient?
    var storageVolumes: AnyCancellable?
    var unmountedScanVolumes: Set<String> = []
    var savedLocationCheck: Task<Void, Never>?
    @Published var resultsRevision = 0
    private let launcher = EngineLauncher()
    private let connectionProvider: (() async throws -> EbbClient)?
    private var eventsTask: Task<Void, Never>?
    private var pollingTask: Task<Void, Never>?
    let pages = PageLoadState()
    var workspaceRefresh: WorkspaceRefreshRequest?
    var reviewRefreshTasks: [UUID: Task<Void, Never>] = [:]
    var reviewRefreshTask: Task<Void, Never>? { reviewRefreshTasks[reviewRefreshID] }
    var reviewRefreshID = UUID()
    var reviewQueueReadID = UUID()
    private var connectionTask: Task<Void, Never>?
    private var stopping = false
    var maintenanceRequest: UUID?
    var restoreRequest: UUID?
    var appRemovalHistoryPlanID: String?
    var settingsReadRequest = UUID()
    private var settingsSaveRequest = UUID()
    @Published var restoreNotice: RestoreNotice?
    @Published var showRestoreNotice = false

    init(appsState: InstalledAppsState? = nil, maintenanceState: MaintenanceState? = nil, brewState: BrewState? = nil, backgroundItemsState: BackgroundItemsState? = nil, removedApps: RemovedAppsState? = nil, connectionProvider: (() async throws -> EbbClient)? = nil, imageSearch: ImageSearch? = nil, appObservationDefaults: UserDefaults? = nil) {
        self.imageSearch = imageSearch ?? ImageSearch()
        self.appObservationDefaults = appObservationDefaults
        watchesRemovedApps = appObservationDefaults?.bool(forKey: Self.appWatchLaunchPreference) == true
        self.backgroundItemsState = backgroundItemsState ?? BackgroundItemsState()
        self.appsState = appsState ?? InstalledAppsState()
        self.removedApps = removedApps ?? RemovedAppsState()
        self.maintenanceState = maintenanceState ?? MaintenanceState()
        let catalog = brewState ?? BrewState()
        self.brewState = catalog
        appUpdates = AppUpdatesState(catalog: catalog)
        self.connectionProvider = connectionProvider
        backgroundChanges = self.backgroundItemsState.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        brewChanges = self.brewState.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        appInspectionChanges = appInspection.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        removedAppsChanges = self.removedApps.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        folderDuplicateChanges = folderDuplicateSearch.$phase.sink { [weak self] phase in
            guard let self else { return }
            if phase.displayed?.id != self.folderDuplicateSearch.phase.displayed?.id,
               self.duplicateChoices.independentFolder != nil {
                self.duplicateChoices.resetResultChoices(for: phase.displayed?.result,
                    replacing: self.folderDuplicateSearch.phase.displayed?.result)
            }
            self.objectWillChange.send()
        }
        imageSearchChanges = self.imageSearch.objectWillChange.merge(with: pdfSearch.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
        bindApplicationObservation()
        observeStorageVolumes(NSWorkspace.shared.notificationCenter)
    }

    deinit {
        eventsTask?.cancel()
        pollingTask?.cancel()
    }

    var client: EbbClient? {
        if case .ready(let client) = connection { return client }
        return nil
    }

    var scanRunning: Bool { !statusUnavailable && (status?.scan.running == true || progress != nil) }
    var duplicateRunning: Bool { duplicates?.running == true || folderDuplicateSearch.isBusy || imageSearch.isBusy || pdfSearch.isBusy }
    var working: Bool { statusUnavailable || scanRunning || duplicateRunning || cleaning || busyAction != nil || maintenanceState.isRunning || brewState.isRunning || appInspection.isBusy || backgroundItemsState.isRunning }
    var supportsDirectAppInspection: Bool { engineCapabilities.contains("direct-app-inspection-v1") }
    var supportsAppObservation: Bool { engineCapabilities.contains("app-observation-review-v1") }
    var supportsBoundChangeChecks: Bool { engineCapabilities.contains("bound-scan-update-v1") }
    var supportsEscapedProtection: Bool { engineCapabilities.contains("literal-protection-folders-v1") }
    var canReconnect: Bool { connectionTask == nil && !stopping && !cleaning && busyAction == nil && !brewState.isRunning && !backgroundItemsState.isRunning }

    func connect() async {
        guard client == nil, !stopping else { return }
        if let connectionTask { await connectionTask.value; return }
        let task = Task { [weak self] in
            guard let self else { return }
            await openConnection()
            connectionTask = nil
        }
        connectionTask = task
        await task.value
    }

    private func openConnection() async {
        StartupTiming.mark(.connectionStarted)
        connection = .opening
        do {
            await stopConnectionReads()
            try Task.checkCancellation()
            let client: EbbClient
            if let connectionProvider { client = try await connectionProvider() }
            else { client = try await launcher.connect() }
            StartupTiming.mark(.engineConnected)
            let initial: Status = try await client.get("/status?connection=1")
            StartupTiming.mark(.statusDecoded)
            let currentDuplicates: DuplicatesState?
            let capabilities: Set<String>
            if let snapshot = initial.connection {
                currentDuplicates = snapshot.duplicates.state
                capabilities = Set(snapshot.capabilities)
            } else {
                async let duplicateState: DuplicatesState? = try? client.get("/duplicates/current")
                async let engineHealth: Health? = try? client.get("/health")
                currentDuplicates = await duplicateState
                capabilities = Set(await engineHealth?.capabilities ?? [])
            }
            try Task.checkCancellation()
            invalidateResults()
            await removedApps.stop()
            await appInspection.stop(discardingHistory: true)
            await folderDuplicateSearch.stop()
            await imageSearch.stop()
            await pdfSearch.stop()
            try Task.checkCancellation()
            appsState.resetConnection()
            engineCapabilities = capabilities
            supportsAppRemovalSelection = false
            supportsVerifiedDuplicateRemoval = false
            supportsReviewLifecycle = capabilities.contains("review-lifecycle-v1")
            reviews = []
            reviewQueuePhase = .unloaded
            reviewQueueActionError = nil
            updatesWarning = nil
            if progress != nil { progress = nil }
            liveScan.notice = nil
            liveScan.firstScanLocation = nil
            liveOperations.duplicates = nil
            accept(initial)
            duplicates = currentDuplicates
            connection = .ready(client)
            StartupTiming.mark(.connectionReady)
            checkSavedLocation(on: client)
            if watchesRemovedApps, supportsAppObservation, applicationObservationMayRead { removedApps.start(client: client, paths: appsState.chosenPaths) }
            observe(client)
            startReviewRefresh()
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
        guard !stopping else { return }
        stopping = true
        defer { stopping = false }
        connection = .opening
        busyAction = nil
        cleanupReviewPreparation = nil
        maintenanceRequest = nil
        liveScan.command = .idle
        liveScan.stopRequested = false
        liveScan.firstScanLocation = nil
        showServiceSettings = false
        serviceUpdateRequested = false
        pendingStorageAction = nil
        reviewLocationOwner = nil
        showStoragePicker = false
        pendingPaletteDestination = nil
        commandSearchOwner = nil
        showCommands = false
        paletteSearch.reset()
        reviewAfterPopover = nil
        showReviews = false
        reviewQueueOwner = nil
        sectionHoldTask?.cancel()
        sectionHoldTask = nil
        displayedSection = section
        let connecting = connectionTask
        connecting?.cancel()
        await connecting?.value
        await stopConnectionReads()
        await removedApps.stop()
        await maintenanceState.stop()
        await brewState.stop()
        await backgroundItemsState.stop()
        await appInspection.stop(discardingHistory: true)
        await folderDuplicateSearch.stop()
        await imageSearch.stop()
        await pdfSearch.stop()
        await launcher.stop()
        connection = .opening
    }

    func loadSettings() async {
        guard !Task.isCancelled, let client else { return }
        let request = UUID(); settingsReadRequest = request
        do {
            let value: EbbCore.Settings = try await client.get("/settings")
            guard self.client === client, settingsReadRequest == request, !Task.isCancelled else { return }
            settings = value
            preferencesState.accept(value)
            revealDisplayedSectionIfReady()
        } catch { if self.client === client, settingsReadRequest == request, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func scan(root: String? = nil, full: Bool = true, expectedRootIdentity: String? = nil,
              bindChosenLocation: Bool = false, keepChosenLocation: Bool = false, reconnecting: Meta? = nil) async {
        guard !Task.isCancelled, let client, !working else { return }
        if keepChosenLocation {
            guard bindChosenLocation, let root, !root.isEmpty, supportsKeepingScanFolder else {
                error = "Choose a folder with an updated ebb engine before starting a protected scan."
                return
            }
            error = nil
        }
        busyAction = "Starting scan…"
        let location = root ?? status?.defaultRoot ?? "/System/Volumes/Data"
        let previous = status?.last
        var identity = expectedRootIdentity ?? (previous?.root == location ? previous?.rootIdentity : nil)
        let requiresBinding = bindChosenLocation || identity != nil
        let readsAllFolders = full || (requiresBinding && !supportsBoundChangeChecks)
        liveScan.notice = nil
        liveScan.stopped = false
        liveScan.stopRequested = false
        if previous == nil, !keepChosenLocation {
            liveScan.firstScanLocation = bindChosenLocation ? .unverified(location) :
                identity.map { .verified(path: location, identity: $0) }
        }
        liveScan.command = .starting(readsAllFolders ? .full : .changes, root: location)
        defer { if self.client === client { busyAction = nil; liveScan.command = .idle } }
        do {
            if bindChosenLocation {
                busyAction = "Checking location…"
                let request = StorageSelectionRequest(path: location, expectedRootIdentity: reconnecting?.rootIdentity,
                    reportLocationReason: true, acceptRemountedRoot: reconnecting == nil ? nil : true, requireReadable: true)
                let selection: StorageSelection = try await client.post("/storage/selection", body: request, timeout: 12)
                guard self.client === client, !Task.isCancelled else { return }
                if let reconnecting, status?.last != reconnecting { return }
                guard selection.path == location, !selection.identity.isEmpty, selection.identity.count <= 160 else {
                    error = "This location couldn’t be verified. Choose it again."
                    return
                }
                guard selection.readable == true else {
                    error = "The background service couldn’t confirm read access. Update it, then choose the folder again."
                    return
                }
                identity = selection.identity
                if keepChosenLocation {
                    busyAction = "Saving folder protection…"
                    guard try await keepScanFolder(selection.path, using: client) else { return }
                }
                if previous == nil && status?.last == nil {
                    liveScan.firstScanLocation = .verified(path: location, identity: selection.identity)
                }
                busyAction = "Starting scan…"
            }
            let _: ScanState = try await client.post(identity == nil ? "/scans" : "/storage/scans", body: ScanRequest(root: location, full: readsAllFolders, expectedRootIdentity: identity))
            guard self.client === client, !Task.isCancelled else { return }
            let current: Status = try await client.get("/status")
            guard self.client === client, !Task.isCancelled else { return }
            await reconcile(current, reportRepeatedScanFailure: true)
            guard self.client === client, !Task.isCancelled else { return }
            if status == current, !current.scan.running, !liveScan.stopped, current.last == previous, (current.scan.error ?? "").isEmpty {
                liveScan.notice = .unconfirmed(readsAllFolders ? .full : .changes, root: location)
            }
        } catch EbbClientError.http(let status, _, _) where requiresBinding && (status == 404 || status == 405) {
            if self.client === client, !Task.isCancelled { error = "Update the background service before scanning this location. Your previous results are still available." }
        } catch EbbClientError.http(_, _, let code) where requiresBinding &&
                    (code == "scan-location-changed" || code == "scan-location-unavailable" || ScanLocationFailure(code: code) != nil) {
            guard self.client === client, !Task.isCancelled else { return }
            let failure = ScanLocationFailure(code: code)
            liveScan.notice = .locationUnavailable(location, failure: failure)
            if let reconnecting, status?.last == reconnecting,
               let issue = SavedLocationIssue(root: location, checkCode: code) {
                resetSavedLocationCheck(keeping: issue)
                return
            }
            if let saved = status?.last, saved.root == location, markSavedLocationUnavailable(saved, failure: failure),
               saved != previous || saved.rootIdentity != identity, let issue = currentSavedLocationIssue {
                checkSavedLocation(on: client, recovering: issue)
            }
        } catch EbbClientError.http(let status, _, let code) where status == 409 && code == "operation-busy" {
            if self.client === client, !Task.isCancelled { liveScan.notice = .operationBusy }
        } catch EbbClientError.http(let status, _, let code) where status == 409 && code == "engine-updating" {
            if self.client === client, !Task.isCancelled { liveScan.notice = .serviceChanging }
        } catch { if self.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func stopScan() async {
        guard !Task.isCancelled, !statusUnavailable, let client, busyAction == nil else { return }
        busyAction = "Stopping scan…"
        liveScan.command = .stopping
        defer { if self.client === client { busyAction = nil; liveScan.command = .idle } }
        do {
            let _: ScanState = try await client.delete("/scans/current")
            guard self.client === client, !Task.isCancelled else { return }
            liveScan.stopRequested = true
            await refresh()
        } catch { if self.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func browseForScan(protectingFolder: Bool = false) async {
        guard !working, let owner = client else { return }
        if protectingFolder && !supportsKeepingScanFolder {
            error = "Update the background service to scan a synced folder with protection."
            return
        }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = false
        if protectingFolder {
            picker.prompt = "Protect and scan"
            picker.message = "Choose the local folder used by your sync app. ebb saves a cleanup protection rule before scanning."
        } else {
            picker.prompt = "Scan folder"
        }
        let protection = supportsKeepingScanFolder && !protectingFolder ? ScanFolderProtectionView() : nil
        if let protection {
            picker.accessoryView = protection
            picker.isAccessoryViewDisclosed = true
        }
        guard await picker.begin() == .OK, let url = picker.url, client === owner, !Task.isCancelled else { return }
        await scan(root: url.path, bindChosenLocation: true, keepChosenLocation: protectingFolder || protection?.keepsFolder == true)
    }

    func openFolder(_ requestedPath: String) async {
        let path = status?.last.flatMap { FolderBreadcrumb.recordedPath(requestedPath, root: $0.root) } ?? requestedPath
        if section == .explore, FilePathKey.matches(pendingFolderPath, path), let pending = pages.task {
            // Repeated activation of the same presented folder shares the
            // admitted read instead of restarting it on every click.
            await pending.value
            return
        }
        let alreadyExploring = section == .explore
        // Keep the visible root while a folder opened from the Storage map
        // carried into Browse is being read for the first time.
        if alreadyExploring, self.path.isEmpty, let visible = browseChartSlice { self.path = visible.path }
        pendingFolderPath = path
        section = .explore
        if alreadyExploring { await load() }
    }

    func plan(_ request: PlanRequest, appEntry: ApplicationLibraryEntry? = nil, duplicateDraft: DuplicateReviewDraft? = nil,
              duplicateExpectation: DuplicateReviewExpectation? = nil,
              cleanupReviewDraft: CleanupReviewDraft? = nil, workspaceSelection: WorkspaceSelectionReview? = nil) async {
        func ownsSelection() -> Bool {
            if let draft = cleanupReviewDraft {
                guard cleanupReviewPreparation?.draft.id == draft.id,
                      cleanupReviewPreparation?.isCancelling == false, draft.owns(in: self) else { return false }
            }
            return workspaceSelection?.owns(in: self) != false
        }
        guard !Task.isCancelled, let client, !working, ownsAppReview(request, entry: appEntry),
              ownsSelection() else { return }
        let usesSavedFiles = request.folderSearch == nil && request.app == nil && request.appInspection == nil &&
            (request.duplicates != nil || !request.paths.isEmpty || !request.findingIds.isEmpty || request.preset != nil)
        let savedScanID = status?.last?.id
        let duplicateRevision = duplicateChoices.resultRevision
        func ownsDuplicateSelection() -> Bool {
            duplicateRevision == duplicateChoices.resultRevision &&
                (duplicateDraft.map { $0 == duplicateChoices.reviewDraft } ?? true)
        }
        let refreshBrowseSelection = "A newer scan is available. Select your files again in Browse before reviewing cleanup."
        let refreshFindingSelection = "A newer scan is available. Select your items again in Clean up before reviewing."
        if let scanID = request.findingScanId, status?.last?.id != scanID {
            error = refreshFindingSelection
            return
        }
        if let scanID = request.pathScanId {
            guard status?.last?.id == scanID else {
                error = refreshBrowseSelection
                return
            }
            guard engineCapabilities.contains("browse-review-scan-v1") else {
                error = "File review needs the updated ebb engine. Restart older ebb apps or the background service, then reconnect."
                return
            }
        }
        if usesSavedFiles, !canUseSavedLocation {
            if currentSavedLocationIssue != nil { showStoragePicker = true }
            return
        }
        let fromSelection = workspaceSelection != nil
        let selectionContext = fromSelection ? SavedSelectionContext(store: self) : nil
        if fromSelection, let saved = resumableSelectionReview {
            await openReview(saved, selectionIsCurrent: {
                ownsSelection() && self.canUseSavedLocation && self.reviewPlan == nil &&
                    selectionContext?.matches(self) == true
            })
            return
        }
        busyAction = request.appPaths == nil ? "Preparing cleanup…" : "Preparing app review…"
        defer { if self.client === client { busyAction = nil } }
        var allowsMissingRetainedPaths = false
        do {
            if request.source == "native-left-behind" {
                try await removedApps.waitForCurrentRead()
                guard let inspectionID = request.appInspection, self.client === client, !Task.isCancelled, appInspection.phase.ready?.id == inspectionID else { return }
            }
            if request.appPaths != nil {
                let health: Health = try await client.get("/health")
                guard self.client === client, !Task.isCancelled, ownsAppReview(request, entry: appEntry) else { return }
                supportsAppRemovalSelection = health.capabilities?.contains("selective-app-removal-v1") == true
                guard supportsAppRemovalSelection else {
                    error = "App removal needs the updated ebb engine. Restart older ebb apps or the background service, then refresh."
                    return
                }
            }
            if let duplicateSelection = request.duplicates {
                let health: Health = try await client.get("/health")
                guard self.client === client, !Task.isCancelled, ownsDuplicateSelection() else { return }
                supportsVerifiedDuplicateRemoval = health.capabilities?.contains("verified-duplicate-removal-v1") == true
                let supported: Bool
                if let id = request.folderSearch {
                    guard folderDuplicateSearch.owns(id: id, resultTime: duplicateSelection.resultTime) else { return }
                    supported = health.capabilities?.contains("independent-folder-duplicate-removal-v1") == true
                } else { supported = supportsVerifiedDuplicateRemoval }
                guard supported else {
                    error = "Duplicate removal needs the updated ebb engine. Update the running ebb, then reconnect and search again."
                    return
                }
                let supportsCopySelection = health.capabilities?.contains("duplicate-copy-selection-v1") == true
                if duplicateSelection.copyGroups != nil, !supportsCopySelection {
                    error = "Reviewing selected copies needs the updated ebb engine. Reconnect and try again."
                    return
                }
                allowsMissingRetainedPaths = !supportsCopySelection
            }
            reviewOnly = false
            let prepared: Plan = try await client.post("/plans", body: request)
            let ownsFolder = request.folderSearch.map { folderDuplicateSearch.owns(id: $0, resultTime: request.duplicates?.resultTime ?? "") } ?? true
            let ownsBrowseScan = request.pathScanId.map { status?.last?.id == $0 } ?? true
            let ownsFindingScan = request.findingScanId.map { status?.last?.id == $0 } ?? true
            let ownsDuplicates = request.duplicates == nil || ownsDuplicateSelection()
            let agreesWithCopies = duplicateExpectation?.matches(prepared, allowsMissingRetainedPaths: allowsMissingRetainedPaths)
                ?? (request.duplicates?.copyGroups == nil)
            let agreesWithAppFiles = request.matchesSelectedApplicationFiles(in: prepared)
            let ownsPresentedSelection = ownsSelection()
            if self.client === client, !agreesWithAppFiles || !ownsPresentedSelection {
                rejectPreparedReview(prepared)
            }
            let locationAvailable = !usesSavedFiles || canUseSavedLocation
            guard self.client === client, !Task.isCancelled, ownsBrowseScan, ownsFindingScan, ownsFolder, ownsDuplicates, agreesWithCopies, locationAvailable,
                  ownsPresentedSelection, agreesWithAppFiles, ownsAppReview(request, entry: appEntry) else {
                let retire = request.pathScanId != nil || request.findingScanId != nil || request.duplicates != nil || request.folderSearch != nil ||
                    appEntry != nil || request.appInspection != nil || !ownsPresentedSelection || !agreesWithAppFiles || !locationAvailable
                if retire, PlanRequest.isAddressableReviewID(prepared.id) {
                    // Retire a received review even if its presenter or
                    // connection was cancelled while the plan was being prepared.
                    await Task {
                        let _: EmptyResponse? = try? await client.post("/plans/\(prepared.id)/discard", timeout: 30)
                    }.value
                }
                guard ownsPresentedSelection else {
                    if !Task.isCancelled, workspaceSelection?.isPresented(in: self) == true {
                        error = "File details changed while preparing this review. Check your selection and try again."
                    }
                    return
                }
                if !ownsBrowseScan, self.client === client, !Task.isCancelled { error = refreshBrowseSelection }
                else if !ownsFindingScan, self.client === client, !Task.isCancelled { error = refreshFindingSelection }
                else if !agreesWithCopies, self.client === client, !Task.isCancelled {
                    error = "The cleanup review didn’t match the selected copies. Select them again before reviewing."
                }
                else if !agreesWithAppFiles, self.client === client, !Task.isCancelled, ownsAppReview(request, entry: appEntry) {
                    error = "The review returned different files or actions. Check your app selection and try again."
                }
                return
            }
            if let searchID = request.folderSearch { folderDuplicateSearch.recordReview(prepared.id, searchID: searchID) }
            reviewPlan = prepared
            reviews.removeAll { $0.id == prepared.id }
            reviews.append(PendingReview(plan: prepared))
            if let selectionContext, selectionContext.matches(self), prepared.source == "ui",
               !prepared.approved, let expires = prepared.expirationDate, PlanRequest.isAddressableReviewID(prepared.id) {
                savedSelectionReview = (selectionContext, PendingReview(plan: prepared), expires)
            }
        } catch where !ownsSelection() {
            return
        } catch EbbClientError.http(_, let message, let code) where code == "finding-scan-changed" || code == "path-scan-changed" {
            guard self.client === client, !Task.isCancelled else { return }
            await refresh()
            if self.client === client, !Task.isCancelled, cleanupReviewDraft?.isInWorkspace(self) != false { error = message }
        } catch EbbClientError.http(_, _, let code) where request.folderSearch != nil && ["folder-search-expired", "folder-duplicates-changed"].contains(code ?? "") {
            if self.client === client, !Task.isCancelled, duplicateRevision == duplicateChoices.resultRevision {
                folderDuplicateSearch.invalidate(id: request.folderSearch); reviewPlan = nil
            }
        } catch EbbClientError.http(let status, _, let code) where status == 409 && code == "duplicates-changed" && request.duplicates != nil {
            if self.client === client, !Task.isCancelled, duplicateRevision == duplicateChoices.resultRevision {
                staleDuplicateResultTime = request.duplicates?.resultTime
                reviewPlan = nil
            }
        } catch EbbClientError.http(_, _, let code) where request.appInspection != nil && ["app-inspection-expired", "app-inspection-changed"].contains(code ?? "") {
            if self.client === client, !Task.isCancelled, ownsAppReview(request, entry: appEntry), let id = request.appInspection {
                appInspection.needsRecheck(id: id)
            }
        } catch EbbClientError.http(_, let message, let code) where code == "scan-location-changed" {
            if self.client === client, !Task.isCancelled {
                if savedScanID == status?.last?.id {
                    liveScan.notice = .locationUnavailable(status?.last?.root)
                    if usesSavedFiles, currentSavedLocationIssue == nil {
                        checkSavedLocation(on: client)
                    }
                }
                error = message
            }
        } catch {
            if self.client === client, !Task.isCancelled, ownsAppReview(request, entry: appEntry),
               request.duplicates == nil || ownsDuplicateSelection() {
                self.error = error.localizedDescription
            }
        }
    }

    func execute(_ plan: Plan, approveOnly: Bool,
                 onResult: ((PlanExecutionOutcome, EbbClient) -> Void)? = nil) async throws -> PlanExecutionOutcome? {
        guard !cleaning else { throw PlanReviewError.busy }
        guard let client else { throw URLError(.notConnectedToInternet) }
        guard plan.isUnexpired, rejectedPreparedReviews[plan.id] == nil else { throw PlanReviewError.unavailable }
        guard !duplicateChoices.previewInvalidatedReview(plan) else { throw PlanReviewError.duplicatePreviewChanged }
        if let issue = reviewLocationIssue(for: plan, observedIssue: currentSavedLocationIssue) { throw PlanReviewError.location(issue) }
        cleaning = true
        liveOperations.cleanup = nil
        defer { cleaning = false }
        let outcome: PlanExecutionOutcome
        do {
            let _: Plan = try await client.post("/plans/\(plan.id)/approve")
            guard self.client === client else { throw CancellationError() }
            guard !duplicateChoices.previewInvalidatedReview(plan) else { throw PlanReviewError.duplicatePreviewChanged }
            if approveOnly {
                await refreshReviews()
                return nil
            }
            guard plan.isUnexpired else { throw PlanReviewError.unavailable }
            if let issue = reviewLocationIssue(for: plan, observedIssue: currentSavedLocationIssue) { throw PlanReviewError.location(issue) }
            outcome = try await client.executePlan(plan.id)
        } catch let failure as EbbClientError {
            if case .http(409, _, let code) = failure, code == ScanLocationFailure.accessDenied.rawValue,
               let issue = recordReviewAccessDenial(for: plan, on: client) {
                throw PlanReviewError.location(issue)
            }
            if case .http(_, _, let code) = failure, let issue = DuplicateReviewIssue(rawValue: code ?? ""), self.client === client {
                switch issue {
                case .savedCopiesChanged:
                    if let time = plan.duplicateResultTime, duplicates?.result?.time == time { staleDuplicateResultTime = time }
                case .expired, .changed:
                    folderDuplicateSearch.invalidate(reviewID: plan.id)
                }
                rejectPreparedReview(plan)
            }
            throw failure
        }
        guard self.client === client else { return outcome }
        folderDuplicateSearch.invalidate()
        reviews.removeAll { $0.id == plan.id }
        let completedPaths = FilePathSet(outcome.result.ops.filter { $0.result == "done" }.map(\.path))
        if !completedPaths.isEmpty {
            await appInspection.invalidateFileReports()
            guard self.client === client else { return outcome }
        }
        selectedPaths.subtract(completedPaths)
        let reviewedFindings = Dictionary(grouping: plan.items, by: \.findingId)
        selectedFindings = selectedFindings.filter { id in
            guard let items = reviewedFindings[.some(id)] else { return true }
            return !items.allSatisfy { completedPaths.contains($0.path) }
        }
        invalidateResults()
        // The helper's file outcomes are final. The workspace may still need to reread its scan and findings.
        onResult?(outcome, client)
        await refresh()
        return outcome
    }

    var supportsReferenceDuplicates: Bool { engineCapabilities.contains("duplicate-reference-search-v1") }

    func findDuplicates(minSize: UInt64, path: String? = nil, referencePath: String? = nil) async {
        guard !Task.isCancelled, let client, !working else { return }
        if let folder = duplicateChoices.independentFolder {
            guard !duplicateChoices.independentFolderDisconnected, !duplicateNeedsSubfolder else { return }
            guard supportsFolderDuplicates else { error = "Reconnect to an updated ebb engine to search a folder directly."; return }
            folderDuplicateSearch.search(.init(path: folder, minSize: referencePath == nil ? minSize : nil, referencePath: referencePath), client: client)
            return
        }
        guard duplicateSavedLocationIssue == nil else { return }
        let saved = status?.last
        if let referencePath {
            guard supportsReferenceDuplicates else { error = "Reconnect to an updated ebb engine to find copies of a selected file."; return }
            guard !referencePath.isEmpty else { error = "Choose a file before finding its copies."; return }
        }
        busyAction = "Starting duplicate search…"
        liveOperations.duplicates = nil
        defer { if self.client === client { busyAction = nil } }
        do {
            let state: DuplicatesState = try await client.post("/duplicates", body: DuplicatesRequest(path: path, minSize: referencePath == nil ? minSize : nil, referencePath: referencePath))
            guard self.client === client, !Task.isCancelled else { return }
            duplicates = state
        } catch EbbClientError.http(409, let message, let code) {
            guard self.client === client, !Task.isCancelled, status?.last == saved else { return }
            if let saved, let issue = SavedLocationIssue(root: saved.root, checkCode: code) {
                if currentSavedLocationIssue == nil { resetSavedLocationCheck(keeping: issue) }
            } else { error = message }
        } catch { if self.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func stopDuplicates() async {
        guard !Task.isCancelled, let client, busyAction == nil else { return }
        if imageSearch.isBusy { await imageSearch.cancel().value; return }
        if pdfSearch.isBusy { await pdfSearch.cancel().value; return }
        if folderDuplicateSearch.isBusy { await folderDuplicateSearch.cancel().value; return }
        busyAction = "Stopping duplicate search…"
        defer { if self.client === client { busyAction = nil } }
        do {
            let state: DuplicatesState = try await client.delete("/duplicates/current")
            guard self.client === client, !Task.isCancelled else { return }
            duplicates = state
        } catch { if self.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    @discardableResult
    func saveSettings(_ settings: EbbCore.Settings, matching baseline: EbbCore.Settings? = nil,
                      requireComparison: Bool = false) async -> Bool {
        guard !Task.isCancelled, let client else { return false }
        let supportsComparison = engineCapabilities.contains("settings-compare-v1")
        guard !requireComparison || (baseline != nil && supportsComparison) else { return false }
        let request = UUID(); settingsSaveRequest = request
        settingsReadRequest = UUID()
        do {
            let saved: EbbCore.Settings
            if let baseline, supportsComparison {
                struct SettingsComparison: Encodable {
                    let expected: EbbCore.Settings
                    let desired: EbbCore.Settings
                }
                saved = try await client.post("/settings/compare", body: SettingsComparison(expected: baseline, desired: settings))
            } else {
                saved = try await client.post("/settings", body: settings)
            }
            guard self.client === client, settingsSaveRequest == request, !Task.isCancelled else { return false }
            settingsReadRequest = UUID()
            self.settings = saved
            preferencesState.accept(saved)
            return true
        } catch EbbClientError.http(_, _, let code) where code == "settings-changed" {
            guard self.client === client, settingsSaveRequest == request, !Task.isCancelled else { return false }
            await loadSettings()
            return false
        } catch {
            if self.client === client, settingsSaveRequest == request, !Task.isCancelled { self.error = error.localizedDescription }
            return false
        }
    }

    func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func revealSavedPath(_ path: String) {
        guard canUseSavedLocation else { return }
        reveal(path)
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    private func observe(_ client: EbbClient) {
        eventsTask = Task { [weak self] in
            for attempt in 0..<5 {
                do {
                    guard self?.client === client, !Task.isCancelled else { return }
                    let events = try await client.events()
                    do {
                        for try await event in events {
                            guard self?.client === client, !Task.isCancelled else { break }
                            if self?.updatesWarning != nil { self?.updatesWarning = nil }
                            let effective = attempt > 0 && event.name == "hello"
                                ? EbbEvent(name: "sync.required", data: Data())
                                : event
                            let coalesced = try await events.coalescePendingRefresh(effective)
                            try await self?.receive(coalesced, from: client)
                        }
                    } catch {
                        await events.close()
                        throw error
                    }
                    await events.close()
                } catch is CancellationError {
                    return
                } catch {
                    // A failed read and an unexpected end of stream both need a fresh status.
                }
                guard self?.client === client, !Task.isCancelled else { return }
                if self?.updatesWarning == nil {
                    self?.updatesWarning = "Restoring live updates…"
                    if self?.scanRunning == true { await self?.pollConnection(client) }
                }
                do { try await Task.sleep(nanoseconds: UInt64(1 << attempt) * 1_000_000_000) }
                catch { return }
            }
            if self?.client === client { self?.updatesWarning = "Live updates are unavailable. Reconnect to restore them." }
        }
        let pollInterval = connectionPollNanoseconds
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: pollInterval)
                    guard self?.client === client else { return }
                    await self?.pollConnection(client)
                } catch { return }
            }
        }
    }

    private func stopConnectionReads() async {
        let events = eventsTask
        let polling = pollingTask
        let refresh = workspaceRefresh?.task
        let reviewReads = Array(reviewRefreshTasks.values)
        let page = pages.task
        events?.cancel()
        polling?.cancel()
        cancelRefresh()
        cancelReviewRefresh()
        cancelPageLoad()
        await events?.value
        await polling?.value
        await refresh?.value
        await page?.value
        for read in reviewReads { await read.value }
        eventsTask = nil
        pollingTask = nil
    }

    func reconnect() async {
        guard canReconnect else { return }
        brewState.cancelReview()
        connection = .opening
        await connect()
    }

    func togglePath(_ path: String, isProtected: Bool = false) {
        if selectedPaths.contains(path) { selectedPaths.remove(path) }
        else if !isProtected, canUseSavedLocation { selectedPaths.insert(path) }
    }

    var cleanupSelection: PlanRequest {
        .init(findingIds: selectedFindings.sorted(), findingScanId: selectedFindings.isEmpty ? nil : findingsState.read.scanID,
              paths: selectedPaths.sortedPaths(), pathScanId: selectedPaths.isEmpty ? nil : status?.last?.id, source: "ui")
    }


}
