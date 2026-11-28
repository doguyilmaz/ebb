import EbbCore
import Foundation

struct AppFileEvidenceCheck {
    let result: AppInspectionReady
    let isCurrent: Bool
    let isChecking: Bool
    let refresh: (() -> Bool)?
    let stop: (() -> Void)?
    var failureDetails: String? = nil
    var showChanges: (() -> Void)? = nil

    var timestamp: String {
        (isCurrent ? "Last check · " : "Earlier check · ") +
            result.receivedAt.formatted(date: .abbreviated, time: .shortened)
    }

    func location(at path: String) -> ApplicationInspectionLocation? {
        result.report.locations.first { $0.path.utf8.elementsEqual(path.utf8) }
    }

    func file(matching earlier: ApplicationInspectionLocation, application: ApplicationMetadata) -> AppFileNode? {
        guard application == result.report.application, earlier.observationRevision?.isEmpty == false,
              location(at: earlier.path) == earlier else { return nil }
        return result.inventory.file(at: earlier.path)
    }
}
