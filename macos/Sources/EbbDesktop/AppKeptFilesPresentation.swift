import EbbCore
import Foundation

struct AppKeptFilesPresentation {
    let kept: [ApplicationInspectionLocation]
    let visible: [ApplicationInspectionLocation]

    init(report: ApplicationInspectionReport, query: String) {
        kept = report.locations.filter { !$0.canSelectForRemoval }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        visible = term.isEmpty ? kept : kept.filter { location in
            let presentation = InspectedAppFilePresentation(location: location)
            let evidence = AppFileEvidence(location: location)
            return [location.path, presentation.title, presentation.detail, presentation.group.rawValue,
             location.reason ?? "", location.keptBecause ?? "", evidence.title, evidence.target ?? "", evidence.identifier ?? "", evidence.serviceLabel ?? "", evidence.conflictingConfiguration ?? "",
             location.otherApplication?.name ?? "", location.otherApplication?.path ?? "", location.otherApplication?.bundleId ?? ""]
                .contains { $0.localizedStandardContains(term) }
        }
    }

    func selected(_ path: String?) -> ApplicationInspectionLocation? {
        visible.first { FilePathKey.matches($0.path, path) } ?? visible.first
    }

    func node(for location: ApplicationInspectionLocation) -> AppFileNode {
        let presentation = InspectedAppFilePresentation(location: location)
        return AppFileNode(key: location.path, title: presentation.title, detail: "",
                    symbol: presentation.group.symbol, bytes: location.bytes, path: location.path,
                    keptReason: location.reason ?? location.keptBecause ?? "This location wasn’t fully checked.", evidence: AppFileEvidence(location: location))
    }
}
