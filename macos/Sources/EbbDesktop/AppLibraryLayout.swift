enum AppLibraryLayout: String, CaseIterable, Identifiable {
    case list, icons
    var id: Self { self }
    var title: String { self == .list ? "List" : "Icons" }
}
