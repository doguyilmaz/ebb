import EbbCore
import Foundation

struct PlanItemPresentation {
    let item: PlanItem

    private var recorded: RecordedAppFilePresentation { .init(path: item.path, context: item.appContext) }
    var title: String { recorded.title }
    var relationship: String? { recorded.relationship }

    var detailFields: [(String, String)] {
        var fields: [(String, String)] = []
        if let context = item.appContext {
            fields.append(("Application", context.name))
            if context.role == "data", context.relation == "recent-documents" {
                fields.append(("Effect", "Removes this saved recent-document list; documents stay in place. The list may be recreated."))
            }
            if context.relation == "container-metadata", let identifier = context.identifier {
                fields.append(("Recorded identifier", identifier))
            }
            if context.relation == "native-host", let program = context.program {
                fields.append(("Connects to", program))
            }
        }
        fields.append(("Location", item.path))
        if let reason = item.blocked { fields.append(("Kept because", reason)) }
        return fields.filter { !$0.1.isEmpty }
    }
}
