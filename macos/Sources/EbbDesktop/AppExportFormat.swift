enum AppExportFormat: String, CaseIterable, Sendable {
    case csv, json
    var title: String { self == .csv ? "Spreadsheet (.csv)…" : "Detailed JSON…" }
}
