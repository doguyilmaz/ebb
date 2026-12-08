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

    var isOverviewReadyToPresent: Bool {
        guard status?.last != nil else { return false }
        if previousDashboard != nil { return isOverviewInitialReady }
        return overviewPhase(.map) != .pending
    }

    func overviewPhase(_ part: OverviewReadPart) -> OverviewReadPhase { overviewReads[part] ?? .pending }

    func retryOverviewComparison() {
        overviewReads[.comparison] = .pending
        overviewComparisonAttempt = UUID()
    }

    func previousScan(before snapshot: Meta) -> Meta? {
        let matching = history.filter(HistoryScanSource(snapshot).contains)
        guard let index = matching.firstIndex(where: { $0.id == snapshot.id }), index + 1 < matching.count else { return nil }
        return matching[index + 1]
    }

    func comparablePreviousScan(before snapshot: Meta) -> Meta? {
        guard let previous = previousScan(before: snapshot), ScanComparisonCoverage(from: previous, to: snapshot) == nil else { return nil }
        let change = snapshot.scanned > previous.scanned ? snapshot.scanned - previous.scanned : previous.scanned - snapshot.scanned
        return change >= 10_000_000 ? previous : nil
    }

    func loadPreviousScan() async {
        guard section == .overview, isOverviewInitialReady, let client, let last = status?.last,
              !history.contains(where: { $0.id == last.id }) else { return }
        guard let response: HistoryResponse = try? await client.get("/history"),
              !Task.isCancelled, self.client === client, status?.last == last else { return }
        history = response.snapshots
    }

    func loadOverviewComparison() async {
        guard !Task.isCancelled, section == .overview, overviewPhase(.comparison) != .ready else { return }
        let source = SavedScanSource(store: self)
        guard let client = source.client, let scan = source.scan else { return }
        let attempt = overviewComparisonAttempt
        let revision = resultsRevision
        let result = await OverviewReadResult.read(.comparison, client: client, snapshot: scan)
        guard !Task.isCancelled, section == .overview, source.owns(self),
              attempt == overviewComparisonAttempt, revision == resultsRevision else { return }
        publishOverview(result, for: .comparison)
    }

    func loadOverview(client: EbbClient, request: UUID, force: Bool) async -> Bool {
        guard let snapshot = status?.last else { return false }
        let parts = OverviewReadPart.allCases.filter { $0 != .comparison && (force || overviewPhase($0) != .ready) }
        if parts.contains(.findings) { pages.loadedSections.remove(.findings) }
        for part in parts where overviewPhase(part).error != nil {
            overviewReads[part] = .pending
        }
        guard !parts.isEmpty else {
            revealDisplayedSectionIfReady()
            return true
        }
        StartupTiming.mark(.overviewReadsStarted)
        // The first dashboard can open as soon as its map settles. Keep the
        // previous dashboard together when refreshing an already visible scan.
        let initialSet: Set<OverviewReadPart> = previousDashboard == nil
            ? [.map] : [.capacity, .findings, .ages, .map]
        return await withTaskGroup(of: OverviewGroupEvent.self, returning: Bool.self) { group in
            for part in parts {
                group.addTask { .part(part, await OverviewReadResult.read(part, client: client, snapshot: snapshot)) }
            }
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
                    if part == .map { StartupTiming.mark(.folderMapReceived) }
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
                        return parts.allSatisfy { overviewPhase($0) == .ready }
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
            return parts.allSatisfy { overviewPhase($0) == .ready }
        }
    }

    private func publishOverview(_ result: OverviewReadResult, for part: OverviewReadPart) {
        switch result {
        case .capacity(let disk): volume = disk
        case .findings(let response):
            acceptCleanupFindings(response, includesIgnored: false)
            if let scanID = response.scanId, scanID == status?.last?.id {
                pages.loadedSections.insert(.findings)
            }
        case .ages(let response): ages = response
        case .presets(let response): presets = response
        case .comparison(let diff): latestDiff = diff
        case .map(let tree): overviewSlice = tree
        case .failed(let error):
            if part == .findings { findingsState.read.error = error }
            overviewReads[part] = .failed(error)
            return
        }
        overviewReads[part] = .ready
        if part == .map { StartupTiming.mark(.folderMapReady) }
    }
}
