import Combine
import EbbRuntime
import Foundation

@MainActor
final class BrewState: ObservableObject {
    static let installationPreferenceKey = "brew.preferredInstallation"
    private static let recentPackageLimit = 32

    private enum InventoryRecovery {
        case read
        case verify(BrewPendingVerification)

        var verification: BrewPendingVerification? {
            if case .verify(let request) = self { return request }
            return nil
        }
    }

    private struct FeedbackBeforePreparation {
        let package: BrewPackage?
        let heading: String?
        let title: String
        let detail: String
        let error: String?
        let upgrade: BrewUpgradeResult?
        let confirmation: Bool?
        var unread: Bool
    }

    @Published private(set) var inventory: BrewInventory? {
        didSet {
            installed = BrewPackageRows(inventory?.packages ?? [])
            updateCounts = inventory.map { BrewUpdateCounts($0.packages) }
        }
    }
    private(set) var updateCounts: BrewUpdateCounts?
    @Published private(set) var installations: [BrewInstallation] = []
    @Published private(set) var selectedInstallation: BrewInstallation?
    private(set) var workBeforeStop: BrewWork?
    @Published private(set) var work: BrewWork?
    @Published private(set) var error: String?
    @Published private(set) var phase: BrewExecutionPhase?
    @Published private(set) var noticeDetail = "Review each change before it runs."
    @Published private(set) var hasUnreadResult = false
    @Published private(set) var operationRevealRequest: UUID?
    @Published private(set) var notice = "Read installed versions to see your Homebrew packages."
    @Published private var readingVerification: BrewPendingVerification?
    @Published var review: BrewReview?
    @Published var query = "" { didSet { if query != oldValue { rebuild(resetPosition: true) } } }
    @Published var filter: BrewFilter = .updates {
        didSet {
            guard filter != oldValue else { return }
            if filter != .updates { updateScope = .all }
            rebuild(resetPosition: true)
        }
    }
    @Published private(set) var updateScope: BrewUpdateScope = .all
    private var installed = BrewPackageRows()
    @Published private(set) var visiblePackages = BrewPackageRows()
    @Published private var inspectedID: String?
    private var keepsInspection = false
    var selectedID: String? {
        get { inspectedID }
        set { keepsInspection = newValue != nil; inspectedID = newValue }
    }
    private(set) var listContext = UUID()
    var position: CGFloat = 0
    typealias InventoryReader = @MainActor () async throws -> BrewInventory
    typealias ReviewPreparer = @MainActor (BrewPackage?) async throws -> BrewReview
    typealias ManagementPreparer = @MainActor (BrewPackageOperation, BrewPackage) async throws -> BrewReview
    typealias Performer = @MainActor (BrewReview, @escaping @Sendable (BrewExecutionPhase) async -> Void) async throws -> BrewInventory
    private let readInventory: InventoryReader
    private let discoverInstallations: @MainActor () async -> [BrewInstallation]
    private let chooseInstallation: @MainActor (BrewInstallation) async throws -> Void
    private let preferences: UserDefaults?
    private var installationToRestore: BrewInstallation?
    private let prepareReview: ReviewPreparer
    private let prepareManagement: ManagementPreparer
    private let performReview: Performer
    private var owned: Task<Void, Never>?
    private var owner: UUID?
    private(set) var activePackageName: String?
    private(set) var operationPackage: BrewPackage?
    private(set) var workInstallation: BrewInstallation?
    private(set) var packageResultHeading: String?
    private(set) var upgradeResult: BrewUpgradeResult?
    private var inventoryExecutable: String?
    private var inventoryRecovery: [String: InventoryRecovery] = [:]
    private var recentPackageChanges: [BrewInstallation: [BrewLastPackageChange]] = [:]
    private var lastAppPackageChanges: [BrewInstallation: BrewLastPackageChange] = [:]
    private var observedConfirmation: Bool?
    private var feedbackBeforePreparation: FeedbackBeforePreparation?
    private var operationRevealPackageID: String?
    private var currentRecovery: InventoryRecovery? { inventoryExecutable.flatMap { inventoryRecovery[$0] } }
    var inventoryNeedsRefresh: Bool { currentRecovery != nil }
    var isVerifyingResult: Bool { work == .reading && readingVerification != nil }
    var isReadingOperationResult: Bool { phase == .checkingInventory || readingVerification != nil }
    var needsResultVerification: Bool { currentRecovery?.verification != nil }
    var resultConfirmed: Bool? { observedConfirmation ?? upgradeResult?.confirmed }
    var recentResults: [BrewLastPackageChange] { selectedInstallation.flatMap { recentPackageChanges[$0] } ?? [] }
    var lastPackageChange: BrewLastPackageChange? { recentResults.first }
    var lastAppPackageChange: BrewLastPackageChange? { selectedInstallation.flatMap { lastAppPackageChanges[$0] } }
    var isRunning: Bool { owner != nil }
    var selected: BrewPackage? {
        guard let selectedID else { return listing.first }
        return inspectablePackage(selectedID) ?? listing.first
    }
    var selectedOutsideResults: Bool {
        guard let selected, installedPackage(selected.id) != nil else { return false }
        return visiblePackages.index(of: selected.id) == nil
    }

    func installedPackage(_ id: String) -> BrewPackage? { installed[id] }

    private func inspectablePackage(_ id: String) -> BrewPackage? {
        if let installed = installedPackage(id) { return installed }
        if let operationPackage, operationPackage.id == id { return operationPackage }
        return recentChange(for: id)?.package
    }

    func recentChange(for id: String) -> BrewLastPackageChange? {
        guard let installation = selectedInstallation else { return nil }
        if let change = recentPackageChanges[installation]?.first(where: { $0.package.id == id }) {
            return change
        }
        let lastAppChange = lastAppPackageChanges[installation]
        return lastAppChange?.package.id == id ? lastAppChange : nil
    }

    func needsResultVerification(in installation: BrewInstallation) -> Bool {
        inventoryRecovery[installation.executable]?.verification != nil
    }

    func showOperationPackage(_ id: String) {
        guard operationPackage?.id == id else { return }
        revealPackage(id)
    }

    func showLastPackageChange(_ change: BrewLastPackageChange) {
        guard selectedInstallation == change.installation, recentChange(for: change.package.id)?.id == change.id else { return }
        revealPackage(change.package.id)
    }

    private func revealPackage(_ id: String) {
        selectedID = id
        let listed = visiblePackages.index(of: id) != nil
        operationRevealPackageID = listed ? id : nil
        operationRevealRequest = listed ? UUID() : nil
    }

    func takeOperationRevealRequest() -> UUID? {
        guard let request = operationRevealRequest else { return nil }
        let packageID = operationRevealPackageID
        operationRevealPackageID = nil
        operationRevealRequest = nil
        guard let id = selectedID, id == packageID, visiblePackages.index(of: id) != nil else { return nil }
        return request
    }

    func revealSelection() {
        if filter != .all { filter = .all }
        if !query.isEmpty { query = "" }
    }

    func showUpdates(_ scope: BrewUpdateScope) {
        guard filter != .updates || updateScope != scope else { return }
        updateScope = scope
        if filter == .updates { rebuild(resetPosition: true) }
        else { filter = .updates }
    }

    convenience init(service: BrewService = BrewService(), preferences: UserDefaults = .standard) {
        self.init(read: { try await service.inventory() }, prepare: { try await service.prepare(package: $0) },
                  performWithProgress: { try await service.performAndReadInventory($0, progress: $1) }, manage: { try await service.prepare($0, for: $1) },
                  discover: { await service.installations() }, choose: { try await service.selectInstallation($0) }, preferences: preferences)
    }
    convenience init(read: @escaping InventoryReader, prepare: @escaping ReviewPreparer, perform: @escaping @MainActor (BrewReview) async throws -> BrewInventory, manage: @escaping ManagementPreparer = { _, _ in throw BrewError.unsupportedManagement }) {
        self.init(read: read, prepare: prepare, performWithProgress: { value, _ in try await perform(value) }, manage: manage)
    }
    init(read: @escaping InventoryReader, prepare: @escaping ReviewPreparer, performWithProgress: @escaping Performer,
         manage: @escaping ManagementPreparer = { _, _ in throw BrewError.unsupportedManagement },
         discover: @escaping @MainActor () async -> [BrewInstallation] = { [] },
         choose: @escaping @MainActor (BrewInstallation) async throws -> Void = { throw BrewError.installationUnavailable($0) },
         preferences: UserDefaults? = nil) {
        readInventory = read; prepareReview = prepare; performReview = performWithProgress; prepareManagement = manage
        discoverInstallations = discover; chooseInstallation = choose
        self.preferences = preferences
        let saved = preferences?.string(forKey: Self.installationPreferenceKey).flatMap(BrewInstallation.init(rawValue:))
        installationToRestore = saved
        selectedInstallation = saved
        inventoryExecutable = saved?.executable
    }
    func acknowledgeResult() {
        hasUnreadResult = false
        feedbackBeforePreparation?.unread = false
    }
    func loadInstallations() async {
        let available = await discoverInstallations()
        if !Task.isCancelled, installations != available { installations = available }
    }
    func read() async {
        await run(.reading) {
            await self.loadInstallations()
            try await self.restoreInstallationIfNeeded()
            return .inventory(try await self.readSelectedInventory())
        }
    }
    func switchInstallation(_ installation: BrewInstallation) async {
        guard review == nil, installations.contains(installation), selectedInstallation != installation else { return }
        await run(.reading, installation: installation) {
            try await self.chooseInstallation(installation)
            self.installationToRestore = nil
            self.preferences?.set(installation.rawValue, forKey: Self.installationPreferenceKey)
            self.inventoryExecutable = installation.executable
            self.selectedInstallation = installation
            self.inventory = nil
            self.selectedID = nil
            self.rebuild(resetPosition: true)
            try Task.checkCancellation()
            return .inventory(try await self.readSelectedInventory())
        }
    }
    func prepare(_ package: BrewPackage?) async {
        guard !inventoryNeedsRefresh else { return }
        await run(.preparing, package: package) {
            try await self.restoreInstallationIfNeeded()
            let value = try await self.prepareReview(package)
            return .review(try self.checkedReview(value))
        }
    }
    func prepare(_ operation: BrewPackageOperation, for package: BrewPackage) async {
        guard !inventoryNeedsRefresh else { return }
        await run(.preparing, package: package) {
            try await self.restoreInstallationIfNeeded()
            let value = try await self.prepareManagement(operation, package)
            return .review(try self.checkedReview(value))
        }
    }
    func perform(_ value: BrewReview) async {
        guard review == value, value.action.canPerform, !inventoryNeedsRefresh else { return }
        if let package = value.package, selectedID == package.id { keepsInspection = true }
        review = nil
        await run(BrewWork(action: value.action), review: value) {
            let owner = self.owner
            return .inventory(try await self.performReview(value) { [weak self] phase in
                await self?.receive(phase, owner: owner)
            })
        }
    }
    func requestStop() {
        guard let owned, let work, work != .stopping else { return }
        workBeforeStop = work
        self.work = .stopping
        owned.cancel()
    }
    func cancelReview() {
        if work == .preparing { requestStop() }
        if review != nil { review = nil }
    }
    func stop() async { cancelReview(); requestStop(); await owned?.value }

    private func restoreInstallationIfNeeded() async throws {
        guard let installationToRestore else { return }
        try await chooseInstallation(installationToRestore)
        self.installationToRestore = nil
        try Task.checkCancellation()
    }

    private func readSelectedInventory() async throws -> BrewInventory {
        if let verification = currentRecovery?.verification {
            operationPackage = verification.package
            activePackageName = verification.package.name
            if selectedID == nil { selectedID = verification.package.id }
            readingVerification = verification
        }
        let value = try await readInventory()
        if let inventoryExecutable, value.executable != inventoryExecutable { throw BrewError.staleReview }
        return value
    }

    private func checkedReview(_ value: BrewReview) throws -> BrewReview {
        if let inventoryExecutable, value.executable != inventoryExecutable { throw BrewError.staleReview }
        return value
    }

    private func recordRecovery(for review: BrewReview?, commandFinished: Bool) {
        guard let review else { return }
        inventoryRecovery[review.executable] = BrewPendingVerification(review: review, commandFinished: commandFinished)
            .map(InventoryRecovery.verify) ?? .read
    }
    private func receive(_ phase: BrewExecutionPhase, owner: UUID?) {
        guard let owner, self.owner == owner, work != .stopping else { return }
        self.phase = phase
    }
    private func run(_ work: BrewWork, review reviewed: BrewReview? = nil, package: BrewPackage? = nil,
                     installation: BrewInstallation? = nil,
                     operation: @escaping @MainActor () async throws -> BrewResponse) async {
        guard !isRunning, !Task.isCancelled else { return }
        cancelReview()
        if work == .preparing {
            // Retry preparation against the same settled status after a
            // failed or cancelled attempt. Preparing a review changes no package.
            feedbackBeforePreparation = feedbackBeforePreparation ?? FeedbackBeforePreparation(
                package: operationPackage, heading: packageResultHeading, title: notice, detail: noticeDetail,
                error: error, upgrade: upgradeResult, confirmation: observedConfirmation, unread: hasUnreadResult)
        } else {
            feedbackBeforePreparation = nil
        }
        let id = UUID(); owner = id; phase = nil; error = nil; hasUnreadResult = false
        if operationRevealRequest != nil { operationRevealPackageID = nil; operationRevealRequest = nil }
        operationPackage = reviewed?.package ?? package
        workInstallation = reviewed.flatMap { BrewInstallation(executable: $0.executable) }
            ?? installation ?? selectedInstallation
        activePackageName = operationPackage?.name
        packageResultHeading = nil
        upgradeResult = nil
        observedConfirmation = nil
        self.work = work
        let task = Task { [weak self] in
            guard let self else { return }
            var verifiedResult = false
            var prepared: BrewReview?
            do {
                let result = try await operation(); try Task.checkCancellation()
                guard owner == id else { return }
                switch result {
                case .inventory(let value):
                    if let reviewed, reviewed.executable != value.executable { throw BrewError.staleReview }
                    inventoryExecutable = value.executable
                    inventoryRecovery[value.executable] = nil
                    let installation = BrewInstallation(executable: value.executable)
                    if selectedInstallation != installation { selectedInstallation = installation }
                    inventory = value; rebuild(resetPosition: false)
                    if let verification = readingVerification {
                        present(verification.check(value))
                        verifiedResult = true
                    } else if case .upgrade(let package) = reviewed?.action {
                        let result = BrewUpgradeResult(reviewed: package, inventory: value)
                        upgradeResult = result
                        notice = result.title(for: package.name)
                        noticeDetail = result.detail
                        packageResultHeading = result.heading(observationOnly: false)
                    } else if let verification = BrewPendingVerification(review: reviewed, commandFinished: true) {
                        let outcome = verification.check(value)
                        if outcome.confirmed {
                            observedConfirmation = true
                            presentCompletion(work, inventory: value)
                        }
                        else { present(outcome) }
                    } else {
                        presentCompletion(work, inventory: value)
                    }
                case .review(let value):
                    if inventoryExecutable == nil { inventoryExecutable = value.executable }
                    prepared = value
                }
            } catch {
                guard owner == id else { return }
                let verification = readingVerification
                if work.reportsResult, phase == .applying || phase == .checkingInventory {
                    recordRecovery(for: reviewed, commandFinished: phase == .checkingInventory)
                }
                if needsResultVerification, verification != nil || phase == .checkingInventory {
                    packageResultHeading = error is CancellationError ? "Verification stopped" : "Result needs verification"
                } else if needsResultVerification, phase == .applying, error is CancellationError {
                    packageResultHeading = "Result needs verification"
                }
                if error is CancellationError {
                    if work == .preparing {
                        notice = "Review cancelled · no package change was started"
                        noticeDetail = "Review each change before it runs."
                    } else if work == .reading && verification == nil {
                        notice = "Stopped reading Homebrew"
                        noticeDetail = inventoryNeedsRefresh ? "Read the inventory again before another change." : "Read the inventory when you’re ready."
                    } else if work == .reading || phase == .checkingInventory {
                        notice = "Homebrew finished · inventory check stopped"
                        if let verification, !verification.commandFinished { notice = "Stopped checking the reviewed result" }
                        if let activePackageName { notice = "\(activePackageName) · result check stopped" }
                        noticeDetail = phase == .checkingInventory && activePackageName != nil
                            ? "Command finished. Recheck installed packages."
                            : "Read the inventory again before another change."
                    } else if phase == .applying {
                        notice = activePackageName.map { "\($0) · stopped with result unverified" }
                            ?? "Stopped · changes already made may remain. Read again before retrying."
                        noticeDetail = "Changes may remain. Recheck installed packages."
                    } else {
                        notice = activePackageName.map { "\($0) · stopped before changes" } ?? "Homebrew stopped before changes"
                        noticeDetail = "The reviewed command didn’t start."
                    }
                }
                else {
                    self.error = error.localizedDescription
                    noticeDetail = if phase == .applying { "Changes may remain. Recheck installed packages." }
                    else if inventory == nil { "Read the inventory again when you’re ready." }
                    else if inventoryNeedsRefresh { "Previous results are kept. Read inventory again before another change." }
                    else { "Previous results are kept. Open details before retrying." }
                    switch error {
                    case BrewError.followUpFailed:
                        recordRecovery(for: reviewed, commandFinished: true)
                        notice = activePackageName.map { "\($0) · inventory couldn’t be checked" } ?? "Homebrew finished · inventory couldn’t be checked"
                        noticeDetail = "Command finished. Recheck installed packages."
                        if needsResultVerification { packageResultHeading = "Result needs verification" }
                    case BrewError.outcomeUnconfirmed:
                        recordRecovery(for: reviewed, commandFinished: true)
                        notice = activePackageName.map { "\($0) · requested result not confirmed" } ?? "Homebrew finished · requested result not confirmed"
                        noticeDetail = "Check the installed package before retrying."
                        if needsResultVerification { packageResultHeading = "Result not confirmed" }
                    case BrewError.commandFailed where phase == .applying:
                        notice = activePackageName.map { "Command failed · \($0)" } ?? "Homebrew command failed"
                        if activePackageName != nil { packageResultHeading = "Command failed" }
                    case BrewError.applicationOpened(let name): notice = "Operation stopped · \(name) opened"
                    case BrewError.applicationRunning(let name): notice = "Close \(name) before changing its installation"
                    case BrewError.installationUnavailable(let installation):
                        packageResultHeading = nil
                        notice = "\(installation.rawValue) is unavailable"
                        noticeDetail = installations.contains { $0 != installation }
                            ? "Choose another installation below, or make this one available and read again."
                            : "Make this installation available, then read again."
                    default:
                        if work == .preparing { notice = "The Homebrew review couldn’t be prepared" }
                        else { notice = activePackageName.map { "\($0) · Homebrew needs attention" } ?? "Homebrew needs attention" }
                    }
                }
            }
            guard owner == id else { return }
            if let reviewed, let package = reviewed.package, let operation = reviewed.action.operation {
                recordLastPackageChange(package, operation: operation, executable: reviewed.executable)
            } else if verifiedResult, let verification = readingVerification, let executable = inventoryExecutable {
                recordLastPackageChange(verification.package, operation: verification.operation, executable: executable, earlierError: recentChange(for: verification.package.id)?.errorMessage)
            }
            if prepared != nil, let feedback = feedbackBeforePreparation {
                operationPackage = feedback.package
                packageResultHeading = feedback.heading
                notice = feedback.title
                noticeDetail = feedback.detail
                error = feedback.error
                upgradeResult = feedback.upgrade
                observedConfirmation = feedback.confirmation
                hasUnreadResult = feedback.unread
                feedbackBeforePreparation = nil
            } else {
                hasUnreadResult = work.reportsResult || verifiedResult || (readingVerification != nil && needsResultVerification)
            }
            if readingVerification != nil { readingVerification = nil }
            owner = nil; phase = nil; workBeforeStop = nil; activePackageName = nil; workInstallation = nil; self.work = nil; owned = nil
            if let prepared { review = prepared }
        }
        owned = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func present(_ outcome: BrewPendingVerification.Outcome) {
        notice = outcome.title
        noticeDetail = outcome.detail
        packageResultHeading = outcome.heading
        observedConfirmation = outcome.confirmed
        upgradeResult = outcome.upgrade
    }

    private func presentCompletion(_ work: BrewWork, inventory: BrewInventory) {
        notice = work.completion
        noticeDetail = "Inventory checked " + DiskFormat.date(inventory.readAt)
        packageResultHeading = work.packageCompletionHeading
    }

    private func recordLastPackageChange(_ package: BrewPackage, operation: BrewPackageOperation, executable: String, earlierError: String? = nil) {
        guard let installation = BrewInstallation(executable: executable), installation == selectedInstallation else { return }
        let change = BrewLastPackageChange(installation: installation, package: package, operation: operation,
            heading: packageResultHeading, title: notice, detail: noticeDetail, errorMessage: error ?? earlierError, recordedAt: Date(), confirmed: resultConfirmed == true,
            needsAttention: error != nil || needsResultVerification || resultConfirmed == false)
        recentPackageChanges[installation, default: []].removeAll { $0.package.id == package.id }
        recentPackageChanges[installation, default: []].insert(change, at: 0)
        if recentPackageChanges[installation, default: []].count > Self.recentPackageLimit {
            recentPackageChanges[installation, default: []].removeLast()
        }
        if package.isApplicationCask { lastAppPackageChanges[installation] = change }
    }

    private func rebuild(resetPosition: Bool) {
        if resetPosition { listContext = UUID(); position = 0 }
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filter = filter, updateScope = updateScope
        if filter == .all && words.isEmpty {
            visiblePackages = installed
        } else {
            visiblePackages = BrewPackageRows(installed.packages.filter { package in
                guard filter.includes(package), filter != .updates || updateScope.includes(package) else { return false }
                return words.isEmpty || package.name.localizedCaseInsensitiveContains(words) ||
                    package.token.localizedCaseInsensitiveContains(words) || package.summary.localizedCaseInsensitiveContains(words) ||
                    package.installed.contains { $0.localizedCaseInsensitiveContains(words) } ||
                    package.available?.localizedCaseInsensitiveContains(words) == true
            })
        }
        if keepsInspection, let selectedID, inspectablePackage(selectedID) != nil { return }
        keepsInspection = false
        if inspectedID != listing.first?.id { inspectedID = listing.first?.id }
    }
}
