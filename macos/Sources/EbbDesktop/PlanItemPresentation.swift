import EbbCore
import Foundation

struct PlanItemPresentation {
    let item: PlanItem

    var title: String {
        let name = URL(fileURLWithPath: item.path).lastPathComponent
        guard item.appContext?.role == "data", item.appContext?.relation == "container-metadata" else { return name }
        let identity = name.count > 13 ? String(name.prefix(8)) + "…" + name.suffix(4) : name
        return "App container · " + identity
    }

    var relationship: String? {
        guard let context = item.appContext, context.role == "data" else { return nil }
        switch context.relation {
        case "container-metadata": return "Documents and settings"
        case "native-host": return context.browser.map { $0 + " connection" } ?? "Browser connection"
        default: return nil
        }
    }

    var detailFields: [(String, String)] {
        var fields: [(String, String)] = []
        if let context = item.appContext {
            fields.append(("Application", context.name))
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
