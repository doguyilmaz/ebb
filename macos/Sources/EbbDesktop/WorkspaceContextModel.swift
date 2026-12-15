import Combine
import EbbCore
import Foundation

@MainActor
final class ScanDetailsPresentation: ObservableObject {
    @Published var isShown = false
}

@MainActor
final class WorkspaceContextModel: ObservableObject {
    @Published private(set) var connected: Bool
    @Published private(set) var statusUnavailable: Bool
    @Published private(set) var status: Status?
    @Published private(set) var lastSummary: String?
    private var lastMeta: Meta?
    private var cancellables: Set<AnyCancellable> = []

    init(store: EbbStore) {
        connected = store.client != nil
        statusUnavailable = store.statusUnavailable
        store.$statusUnavailable.dropFirst()
            .sink { [weak self] in self?.statusUnavailable = $0 }
            .store(in: &cancellables)
        status = store.status
        updateSummary(for: store.status?.last)
        store.$connection
            .dropFirst()
            .map { if case .ready = $0 { true } else { false } }
            .removeDuplicates()
            .sink { [weak self] in self?.connected = $0 }
            .store(in: &cancellables)
        store.$status
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] newStatus in
                guard let self else { return }
                self.updateSummary(for: newStatus?.last)
                self.status = newStatus
            }
            .store(in: &cancellables)
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.refreshSummary() }
                .store(in: &cancellables)
        }
    }

    private func updateSummary(for last: Meta?) {
        guard last != lastMeta else { return }
        lastMeta = last
        refreshSummary()
    }

    private func refreshSummary() {
        let summary = lastMeta.map { meta in
            let summary = ScanSummary(meta)
            let context: String
            if summary.readIssues != nil { context = "Limited coverage" }
            else if summary.onlineOnly != nil { context = "Online-only items" }
            else { context = DiskFormat.scanTime(meta.time) }
            return summary.title + " · " + context
        }
        if summary != lastSummary { lastSummary = summary }
    }
}
