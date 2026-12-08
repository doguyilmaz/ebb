import EbbCore

enum OverviewReadResult: Sendable {
    case capacity(StorageBreakdown)
    case findings(FindingsResponse)
    case ages(AgeDistribution)
    case presets([CleanupPreset])
    case comparison(DiffResponse)
    case map(DiskSlice)
    case failed(String)

    static func read(_ part: OverviewReadPart, client: EbbClient, snapshot: Meta) async -> Self {
        do {
            switch part {
            case .capacity: return .capacity(try await client.get("/volume"))
            case .findings: return .findings(try await client.get("/findings"))
            case .ages: return .ages(try await client.get("/ages"))
            case .presets: return .presets(try await client.get("/presets"))
            case .comparison:
                let comparison: DiffResponse = try await client.get(DiskFormat.query("/history/diff", ["to": snapshot.id]))
                guard comparison.to.id == snapshot.id else { throw EbbClientError.invalidResponse }
                if let from = comparison.from, !HistoryScanSource(comparison.to).contains(from) {
                    return .comparison(.init(to: comparison.to))
                }
                return .comparison(comparison)
            case .map:
                return .map(try await WorkspaceMapRead.read(snapshot.root, from: client))
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
