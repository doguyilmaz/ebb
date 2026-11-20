import EbbCore
import Foundation

private enum OverviewGroupEvent: Sendable {
    case part(OverviewReadPart, OverviewReadResult)
    case flushInitial
}

extension EbbStore {
    var isOverviewInitialReady: Bool {
        guard status?.last != nil else { return false }
        let required: [OverviewReadPart] = [.capacity, .findings, .ages, .map]
        return required.allSatisfy { overviewPhase($0) != .pending }
    }

    func overviewPhase(_ part: OverviewReadPart) -> OverviewReadPhase { overviewReads[part] ?? .pending }

    func loadOverview(client: EbbClient, request: UUID, force: Bool) async -> Bool {
        guard let snapshot = status?.last else { return false }
        let parts = OverviewReadPart.allCases.filter { force || overviewPhase($0) != .ready }
        for part in parts where overviewPhase(part).error != nil {
            overviewReads[part] = .pending
        }
        guard !parts.isEmpty else {
            revealDisplayedSectionIfReady()
            return true
        }
        return await withTaskGroup(of: OverviewGroupEvent.self, returning: Bool.self) { group in
            for part in parts {
                group.addTask { .part(part, await OverviewReadResult.read(part, client: client, snapshotID: snapshot.id)) }
            }
            let initialSet: Set<OverviewReadPart> = [.capacity, .findings, .ages, .map]
            var pendingInitial = Set(parts).intersection(initialSet)
            var buffered: [(OverviewReadPart, OverviewReadResult)] = []
            var flushed = pendingInitial.isEmpty
            var receivedCount = 0
            if !flushed {
                group.addTask {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    return .flushInitial
                }
            }
            for await event in group {
                guard !Task.isCancelled, self.client === client, pages.request == request,
                      section == .overview, status?.last == snapshot else {
                    group.cancelAll()
                    return false
                }
                switch event {
                case .part(let part, let result):
                    receivedCount += 1
                    if !flushed {
                        buffered.append((part, result))
                        pendingInitial.remove(part)
                        if pendingInitial.isEmpty {
                            flushed = true
                            for (bufferedPart, bufferedResult) in buffered {
                                publishOverview(bufferedResult, for: bufferedPart)
                            }
                            buffered.removeAll()
                            revealDisplayedSectionIfReady()
                        }
                    } else {
                        publishOverview(result, for: part)
                        revealDisplayedSectionIfReady()
                    }
                    if receivedCount == parts.count {
                        group.cancelAll()
                        return OverviewReadPart.allCases.allSatisfy { overviewPhase($0) == .ready }
                    }
                case .flushInitial:
                    if !flushed {
                        flushed = true
                        for (bufferedPart, bufferedResult) in buffered {
                            publishOverview(bufferedResult, for: bufferedPart)
                        }
                        buffered.removeAll()
                        revealDisplayedSectionIfReady()
                    }
                }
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
