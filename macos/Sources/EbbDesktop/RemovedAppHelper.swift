import EbbCore
import EbbRuntime
import Foundation

struct RemovedAppHelper: Equatable {
    let sessionID: String
    let candidateID: String
    let applicationPath: String
    let item: BackgroundItem

    static func applicationPath(for item: BackgroundItem) -> String? {
        guard item.scope != .systemDaemons, item.status == .targetUnavailable else { return nil }
        let programs = item.applicationReferences.compactMap { reference -> String? in
            if case .program(let path) = reference { return path }
            return nil
        }
        return programs.count == 1 ? programs.first : nil
    }

    func location(in report: ApplicationInspectionReport) -> ApplicationInspectionLocation? {
        guard report.applicationMissing, report.application.path.utf8.elementsEqual(applicationPath.utf8) else { return nil }
        let matches = report.locations.filter { $0.path.utf8.elementsEqual(item.path.utf8) }
        guard matches.count == 1, let location = matches.first, location.launchAgent != nil else { return nil }
        return location
    }

    func review(in inspection: AppInspectionReady) -> PlanRequest? {
        guard item.scope == .userAgents, inspection.expires > Date(),
              let location = location(in: inspection.report), location.canSelectForRemoval,
              let proof = location.launchAgent, proof.scope == nil, proof.conflictPath == nil,
              proof.match == "verified-earlier", proof.targetKind == "program",
              proof.label == item.label, let program = item.executable, proof.target?.utf8.elementsEqual(program.utf8) == true,
              proof.observedAt?.isEmpty == false, proof.registration == "not-registered" else { return nil }
        return PlanRequest(app: applicationPath, appPaths: [location.path], appInspection: inspection.id, source: "native-left-behind")
    }
}
