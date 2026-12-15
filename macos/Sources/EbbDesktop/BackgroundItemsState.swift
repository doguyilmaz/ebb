import EbbRuntime
import Foundation
import SwiftUI

@MainActor
final class BackgroundItemsState: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { rebuild(resetPosition: true) } } }
    @Published var filter: BackgroundItemFilter = .all { didSet { if filter != oldValue { rebuild(resetPosition: true) } } }
    @Published private(set) var snapshot: BackgroundInventorySnapshot?
    @Published private(set) var listing: [BackgroundItem] = []
    @Published var selectedID: String? { didSet { if !FilePathKey.matches(selectedID, oldValue) { checked = nil; conflictingConfiguration = nil; cancelReview() } } }
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var revision = 0
    @Published private(set) var checked: BackgroundLaunchState?
    @Published private(set) var conflictingConfiguration: String?
    @Published private(set) var work: BackgroundWork?
    @Published private(set) var notice = "Configurations are separate from macOS’s loaded helpers."
    @Published var review: BackgroundControlReview?
    private(set) var listContext = UUID()
    var position: CGFloat = 0
    var selected: BackgroundItem? { selectedID.flatMap { id in listing.first { FilePathKey.matches($0.id, id) } } }
    var isRunning: Bool { owner != nil }
    private let readInventory: () async throws -> BackgroundInventorySnapshot
    private let checkItem: (BackgroundItem) async throws -> BackgroundLaunchState
    private let prepareItem: (BackgroundControlAction, BackgroundItem) async throws -> BackgroundControlReview
    private let performReview: (BackgroundControlReview) async throws -> BackgroundLaunchState
    private var loadedRevision: Int?
    private var request: UUID?
    private var owned: Task<Void, Never>?
    private var owner: UUID?

    init(inventory: BackgroundInventory = BackgroundInventory(), service: BackgroundControlService = BackgroundControlService()) {
        readInventory = { try await inventory.scan() }; checkItem = { try await service.check($0) }
        prepareItem = { try await service.prepare($0, for: $1) }; performReview = { try await service.perform($0) }
    }
    init(read: @escaping () async throws -> BackgroundInventorySnapshot, check: @escaping (BackgroundItem) async throws -> BackgroundLaunchState, prepare: @escaping (BackgroundControlAction, BackgroundItem) async throws -> BackgroundControlReview, perform: @escaping (BackgroundControlReview) async throws -> BackgroundLaunchState) {
        readInventory = read; checkItem = check; prepareItem = prepare; performReview = perform
    }
    deinit { owned?.cancel() }
    @discardableResult
    func show(_ item: BackgroundItem) -> Bool {
        guard snapshot?.items.contains(item) == true else { return false }
        filter = .all; query = ""; selectedID = item.id
        return true
    }
    func requestRefresh() { guard !isRunning, !loading else { return }; revision += 1 }
    func load() async {
        guard loadedRevision != revision else { return }
        let current = UUID(), requestedRevision = revision
        request = current; loading = true; error = nil
        defer { if request == current { loading = false } }
        do {
            let value = try await readInventory(); try Task.checkCancellation()
            guard request == current else { return }
            cancelReview(); snapshot = value; checked = nil; conflictingConfiguration = nil; rebuild(resetPosition: false); loadedRevision = requestedRevision
        } catch is CancellationError {} catch { if request == current { self.error = error.localizedDescription } }
    }
    func check(_ item: BackgroundItem) async {
        guard FilePathKey.matches(selectedID, item.id) else { return }; let read = checkItem
        await run(.checking, itemID: item.id) { .checked(item.id, try await read(item)) }
    }
    func prepare(_ action: BackgroundControlAction, for item: BackgroundItem) async {
        guard FilePathKey.matches(selectedID, item.id), checked != nil else { return }; let prepare = prepareItem
        await run(.preparing, itemID: item.id) { .review(try await prepare(action, item)) }
    }
    func perform(_ value: BackgroundControlReview) async {
        guard review == value else { return }; review = nil; let perform = performReview
        await run(value.action == .pause ? .pausing(value.item.title) : .resuming(value.item.title), itemID: value.item.id) { .completed(value.item.id, value.item.title, value.action, try await perform(value)) }
    }
    func requestStop() { guard owned != nil else { return }; work = .stopping; owned?.cancel() }
    func cancelReview() { if work?.isReadOnly == true { requestStop() }; review = nil }
    func stop() async { request = nil; loading = false; cancelReview(); requestStop(); await owned?.value }
    private func run(_ work: BackgroundWork, itemID: String, operation: @escaping () async throws -> BackgroundResponse) async {
        guard !isRunning, !Task.isCancelled else { return }
        let token = UUID(); owner = token; self.work = work; error = nil; review = nil; conflictingConfiguration = nil
        let task = Task { [weak self] in
            do {
                let response = try await operation(); try Task.checkCancellation()
                guard let self, owner == token else { return }
                switch response {
                case .checked(let path, let state):
                    if FilePathKey.matches(selectedID, path) { checked = state; notice = state.title }
                case .review(let value):
                    if FilePathKey.matches(selectedID, value.item.id) { review = value }
                case .completed(let path, let name, let action, let state):
                    if FilePathKey.matches(selectedID, path) { checked = state }
                    notice = action == .pause ? "\(name) paused for your account · configuration kept" : "\(name) allowed and loaded · macOS controls when it runs"
                }
            } catch {
                guard let self, owner == token else { return }
                checked = nil
                if error is CancellationError { notice = work.isReadOnly ? "Check cancelled" : "Request stopped · startup settings may have changed. Check again." }
                else {
                    self.error = error.localizedDescription
                    if let controlError = error as? BackgroundControlError, case .duplicateLabel(let path) = controlError, FilePathKey.matches(selectedID, itemID) {
                        conflictingConfiguration = path
                        notice = "More than one configuration uses this service label"
                    } else {
                        notice = work.isReadOnly ? "This helper needs another check" : "The request needs attention · check the current status"
                    }
                }
            }
            guard let self, owner == token else { return }; self.work = nil; owner = nil; owned = nil
        }
        owned = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }
    private func rebuild(resetPosition: Bool) {
        if resetPosition { listContext = UUID(); position = 0 }
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filter = filter
        listing = (snapshot?.items ?? []).filter { item in
            guard filter.includes(item) else { return false }
            if words.isEmpty || item.title.localizedStandardContains(words) || item.label.localizedStandardContains(words) ||
                item.path.localizedStandardContains(words) || item.executable?.localizedStandardContains(words) == true {
                return true
            }
            return item.applicationReferences.contains { reference in
                reference.declaredIdentifier?.localizedStandardContains(words) == true ||
                    reference.applicationPaths.contains { $0.localizedStandardContains(words) }
            }
        }
        if selected == nil, !FilePathKey.matches(selectedID, listing.first?.id) { selectedID = listing.first?.id }
    }
}
