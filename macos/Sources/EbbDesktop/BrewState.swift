import Combine
import EbbRuntime
import Foundation

@MainActor
final class BrewState: ObservableObject {
    @Published private(set) var inventory: BrewInventory?
    @Published private(set) var work: BrewWork?
    @Published private(set) var error: String?
    @Published private(set) var notice = "Read Homebrew to see what’s installed on this Mac."
    @Published var review: BrewReview?
    @Published var query = "" { didSet { if query != oldValue { rebuild(resetPosition: true) } } }
    @Published var filter: BrewFilter = .updates { didSet { if filter != oldValue { rebuild(resetPosition: true) } } }
    @Published private(set) var listing: [BrewPackage] = []
    @Published var selectedID: String?
    private(set) var listContext = UUID()
    var position: CGFloat = 0
    private let readInventory: () async throws -> BrewInventory
    private let prepareReview: (BrewPackage?) async throws -> BrewReview
    private let performReview: (BrewReview) async throws -> BrewInventory
    private var owned: Task<Void, Never>?
    private var owner: UUID?
    private var reviewRequest = UUID()
    var isRunning: Bool { owner != nil }
    var selected: BrewPackage? { listing.first { $0.id == selectedID } ?? listing.first }

    init(service: BrewService = BrewService()) {
        readInventory = { try await service.inventory() }; prepareReview = { try await service.prepare(package: $0) }; performReview = { try await service.perform($0) }
    }
    init(read: @escaping () async throws -> BrewInventory, prepare: @escaping (BrewPackage?) async throws -> BrewReview, perform: @escaping (BrewReview) async throws -> BrewInventory) {
        readInventory = read; prepareReview = prepare; performReview = perform
    }
    func read() async { await run(.reading) { try await self.readInventory() } }
    func prepare(_ package: BrewPackage?) async {
        guard !isRunning, !Task.isCancelled else { return }
        let request = UUID(); reviewRequest = request
        error = nil
        do {
            let value = try await prepareReview(package)
            guard reviewRequest == request, !isRunning, !Task.isCancelled else { return }; review = value
        } catch { if reviewRequest == request && !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func perform(_ value: BrewReview) async {
        guard review == value else { return }
        review = nil
        await run(value.package.map { .upgrading($0.name) } ?? .refreshing) { try await self.performReview(value) }
    }
    func requestStop() { guard owned != nil else { return }; work = .stopping; owned?.cancel() }
    func cancelReview() { reviewRequest = UUID(); review = nil }
    func stop() async { cancelReview(); requestStop(); await owned?.value }
    private func run(_ work: BrewWork, operation: @escaping () async throws -> BrewInventory) async {
        guard !isRunning, !Task.isCancelled else { return }
        cancelReview()
        let id = UUID(); owner = id; self.work = work; error = nil
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await operation(); try Task.checkCancellation()
                guard owner == id else { return }
                inventory = result; rebuild(resetPosition: false)
                notice = work == .reading ? "Inventory read · automatic catalog refresh is off" : "Homebrew finished · inventory read again"
            } catch {
                guard owner == id else { return }
                if error is CancellationError { notice = "Stopped · changes already made may remain. Read again before retrying." }
                else { self.error = error.localizedDescription; notice = "Homebrew needs attention · previous results are kept" }
            }
            guard owner == id else { return }; owner = nil; self.work = nil; owned = nil
        }
        owned = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }
    private func rebuild(resetPosition: Bool) {
        if resetPosition { listContext = UUID(); position = 0 }
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        listing = (inventory?.packages ?? []).filter { package in
            filter.includes(package) && (words.isEmpty || ([package.name, package.token, package.summary] + package.installed + [package.available ?? ""]).contains { $0.localizedCaseInsensitiveContains(words) })
        }
        if !listing.contains(where: { $0.id == selectedID }) { selectedID = listing.first?.id }
    }
}
