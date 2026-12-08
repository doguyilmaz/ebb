import Combine
import EbbCore
import Foundation

@MainActor
final class PathDetailState: ObservableObject {
    @Published var phase: PathDetailPhase = .idle
    @Published var ages: PathAgePhase = .idle
    private var detailRequest = UUID()
    private var ageRequest = UUID()
    private weak var detailOwner: EbbClient?

    func showRecorded(_ item: FileItem) {
        cancel()
        ages = .idle
        phase = .loaded(PathExplanation(item: item, findings: [], biggest: []))
    }

    func load(client: EbbClient?, path: String) async {
        guard !Task.isCancelled else { return }
        let request = UUID()
        detailRequest = request
        let current = detailOwner === client && phase.details?.item.path.utf8.elementsEqual(path.utf8) == true ? phase.details : nil
        detailOwner = client
        if current == nil {
            ageRequest = UUID()
            ages = .idle
        }
        guard let client else { phase = .unavailable; return }
        phase = current.map(PathDetailPhase.refreshing) ?? .loading
        do {
            let value: PathExplanation = try await client.get(DiskFormat.query("/explain", ["path": path]))
            try Task.checkCancellation()
            guard detailRequest == request else { return }
            guard value.item.path.utf8.elementsEqual(path.utf8) else { throw PathDetailReadError.otherLocation }
            phase = .loaded(value)
        } catch {
            guard detailRequest == request else { return }
            if Task.isCancelled { phase = .idle }
            else if let current { phase = .refreshFailed(current, error.localizedDescription) }
            else { phase = .failed(error.localizedDescription) }
        }
    }

    func ownsCurrentDetails(client: EbbClient?, path: String) -> Bool {
        guard let client else { return false }
        return detailOwner === client && phase.isCurrent && phase.details?.item.path.utf8.elementsEqual(path.utf8) == true
    }

    func canEdit(_ finding: FindingView, client: EbbClient, path: String) -> Bool {
        ownsCurrentDetails(client: client, path: path) &&
            phase.details?.findings.contains(finding) == true
    }

    func applySavedIgnore(_ ignored: Bool, findingID: String, client: EbbClient, path: String) {
        guard detailOwner === client, let details = phase.details, details.item.path.utf8.elementsEqual(path.utf8),
              let index = details.findings.firstIndex(where: { $0.id == findingID }) else { return }
        var findings = details.findings
        findings[index] = findings[index].settingIgnored(ignored)
        let updated = PathExplanation(item: details.item, findings: findings, biggest: details.biggest)
        // The reload triggered by the saved annotation supersedes reads
        // launched before the service acknowledged it.
        detailRequest = UUID()
        switch phase {
        case .refreshing: phase = .refreshing(updated)
        case .refreshFailed(_, let error): phase = .refreshFailed(updated, error)
        default: phase = .loaded(updated)
        }
    }

    func loadAges(client: EbbClient?, path: String) async {
        guard !Task.isCancelled, let client, detailOwner === client,
              let item = phase.details?.item, item.path.utf8.elementsEqual(path.utf8), item.kind == "dir" else { return }
        let request = UUID()
        ageRequest = request
        ages = .loading
        do {
            let value: AgeDistribution = try await client.get(DiskFormat.query("/ages", ["path": path]))
            try Task.checkCancellation()
            guard ageRequest == request, detailOwner === client,
                  phase.details?.item.path.utf8.elementsEqual(path.utf8) == true else { return }
            guard value.path.utf8.elementsEqual(path.utf8) else { throw PathDetailReadError.otherLocation }
            ages = .loaded(value)
        } catch {
            guard ageRequest == request else { return }
            ages = Task.isCancelled ? .idle : .failed(error.localizedDescription)
        }
    }

    func cancel() { detailRequest = UUID(); ageRequest = UUID(); detailOwner = nil }
}
