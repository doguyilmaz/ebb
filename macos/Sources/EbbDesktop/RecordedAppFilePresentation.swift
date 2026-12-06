import EbbCore
import Foundation

/// Describes a recorded observation; never resolves ownership from a path.
struct RecordedAppFilePresentation {
    let path: String
    let context: AppReviewContext?

    var title: String {
        let name = URL(fileURLWithPath: path).lastPathComponent
        if context?.role == "data", context?.relation == "recent-documents" { return "Recent documents · " + URL(fileURLWithPath: path).pathExtension.uppercased() }
        guard context?.role == "data", context?.relation == "container-metadata" else { return name }
        let identity = name.count > 13 ? String(name.prefix(8)) + "…" + name.suffix(4) : name
        return "App container · " + identity
    }

    var relationship: String? {
        guard let context, context.role == "data" else { return nil }
        if let label = context.serviceLabel, !label.isEmpty { return "Background helper" }
        switch context.relation {
        case "container-metadata": return "Documents and settings"
        case "native-host": return context.browser.flatMap { $0.isEmpty ? nil : $0 + " connection" } ?? "Browser connection"
        case "recent-documents": return "Personal history"
        default: return nil
        }
    }

    var summary: String? {
        guard let context, !context.name.isEmpty else { return nil }
        return [context.name, relationship].compactMap { $0 }.joined(separator: " · ")
    }
}
