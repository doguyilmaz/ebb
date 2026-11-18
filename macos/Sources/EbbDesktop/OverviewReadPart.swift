enum OverviewReadPart: CaseIterable, Hashable, Sendable {
    case capacity, findings, ages, presets, comparison, map

    var label: String {
        switch self {
        case .capacity: "Disk details"
        case .findings: "Cleanup findings"
        case .ages: "File ages"
        case .presets: "Cleanup shortcuts"
        case .comparison: "Scan comparison"
        case .map: "Folder map"
        }
    }
}
