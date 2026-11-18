import EbbCore
import Foundation

extension EbbStore {
    func overviewPhase(_ part: OverviewReadPart) -> OverviewReadPhase { overviewReads[part] ?? .pending }

    func loadOverview(client: EbbClient, request: UUID, force: Bool) async -> Bool {
        guard let snapshot = status?.last else { return false }
        let parts = OverviewReadPart.allCases.filter { force || overviewPhase($0) != .ready }
        for part in parts where overviewPhase(part).error != nil {
            overviewReads[part] = .pending
        }
        return await withTaskGroup(of: (OverviewReadPart, OverviewReadResult).self, returning: Bool.self) { group in
            for part in parts {
                group.addTask { (part, await OverviewReadResult.read(part, client: client, snapshotID: snapshot.id)) }
            }
            for await (part, result) in group {
                guard !Task.isCancelled, self.client === client, pages.request == request,
                      section == .overview, status?.last == snapshot else {
                    group.cancelAll()
                    return false
                }
                publishOverview(result, for: part)
            }
            return OverviewReadPart.allCases.allSatisfy { overviewPhase($0) == .ready }
        }
    }

    private func publishOverview(_ result: OverviewReadResult, for part: OverviewReadPart) {
        switch result {
        case .capacity(let disk): volume = disk
        case .findings(let response):
            findings = response.findings
            reclaimable = response.reclaimable
        case .ages(let response): ages = response
        case .presets(let response): presets = response
        case .comparison(let diff): latestDiff = diff
        case .map(let tree): overviewSlice = tree
        case .failed(let error):
            overviewReads[part] = .failed(error)
            return
        }
        overviewReads[part] = .ready
    }
}
