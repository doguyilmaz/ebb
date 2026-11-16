import EbbCore

extension Plan {
    /// The source label alone cannot establish what the review includes.
    var retainedApplicationName: String? {
        guard source == "native-app-reset", !items.isEmpty else { return nil }
        var name: String?
        for item in items {
            guard let context = item.appContext, context.role == "data", !context.name.isEmpty else { return nil }
            if let name, name != context.name { return nil }
            name = context.name
        }
        return name
    }
}
