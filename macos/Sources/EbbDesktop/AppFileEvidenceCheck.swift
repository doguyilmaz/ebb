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
        result.timeLabel(current: isCurrent)
    }

    func location(at path: String) -> ApplicationInspectionLocation? {
        result.location(at: path)
    }

    func file(matching earlier: ApplicationInspectionLocation, application: ApplicationMetadata) -> AppFileNode? {
        guard application == result.report.application, earlier.observationRevision?.isEmpty == false,
              location(at: earlier.path) == earlier else { return nil }
        return result.inventory.file(at: earlier.path)
    }
}
