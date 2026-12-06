import EbbCore

enum ScanComparisonCoverage {
    case from, to, both

    init?(from: Meta, to: Meta) {
        switch (from.hasLimitedCoverage, to.hasLimitedCoverage) {
        case (true, true): self = .both
        case (true, false): self = .from
        case (false, true): self = .to
        case (false, false): return nil
        }
    }

    func title(from fromLabel: String, to toLabel: String) -> String {
        switch self {
        case .from: "\(fromLabel) scan had gaps"
        case .to: "\(toLabel) scan had gaps"
        case .both: "Both scans had gaps"
        }
    }

    static let explanation = "Available files may differ between scans."
}
