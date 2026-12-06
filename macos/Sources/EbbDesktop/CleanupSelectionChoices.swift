import EbbCore
import Foundation

@MainActor
struct CleanupSelectionChoices {
    enum Preset: String, CaseIterable, Identifiable {
        case shown, appGenerated

        var id: Self { self }
        var title: String { self == .shown ? "Items shown" : "All app-generated items" }
        var symbol: String { self == .shown ? "line.3.horizontal.decrease" : "app.dashed" }
    }

    enum Action {
        case add(Preset), uncheckOutside, clear
    }

    struct Choice {
        let additions: Set<String>?
        var outside = 0
        var permanent = 0
        var tools = 0
        var other = 0

        var consequence: String? {
            var descriptions: [String] = []
            if permanent > 0 { descriptions.append("\(permanent.formatted()) with permanent deletion") }
            if tools > 0 { descriptions.append("\(tools.formatted()) \(tools == 1 ? "cleanup tool" : "cleanup tools")") }
            if other > 0 { descriptions.append("\(other.formatted()) with other actions") }
            return descriptions.isEmpty ? nil : descriptions.joined(separator: " · ")
        }
    }

    let checkedCount: Int
    let checkedOutside: Set<String>?
    private let shown: Choice
    private let appGenerated: Choice

    init(shown: [FindingView], findings: [FindingView], checked: Set<String>, isFindingLocations: Bool) {
        checkedCount = checked.count
        let visibleIDs = isFindingLocations ? nil : Set(shown.map(\.id))
        checkedOutside = visibleIDs.map { checked.subtracting($0) }
        self.shown = isFindingLocations ? Choice(additions: nil) :
            Self.summarize(shown, checked: checked, visibleIDs: nil)
        appGenerated = Self.summarize(findings.lazy.filter { $0.safety == "regenerable" },
                                      checked: checked, visibleIDs: visibleIDs)
    }

    subscript(preset: Preset) -> Choice { preset == .shown ? shown : appGenerated }

    private static func summarize(_ findings: some Sequence<FindingView>, checked: Set<String>, visibleIDs: Set<String>?) -> Choice {
        var ids: Set<String> = []
        var outside = 0
        var permanent = 0
        var tools = 0
        var other = 0
        for finding in findings where finding.canReview && !checked.contains(finding.id) {
            guard ids.insert(finding.id).inserted else { continue }
            if visibleIDs?.contains(finding.id) == false { outside += 1 }
            switch CleanupFindingOutcome(finding: finding) {
            case .permanent: permanent += 1
            case .tool: tools += 1
            case .other: other += 1
            default: break
            }
        }
        return Choice(additions: ids, outside: outside, permanent: permanent, tools: tools, other: other)
    }
}
