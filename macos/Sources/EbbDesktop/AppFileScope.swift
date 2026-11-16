enum AppFileScope: String, CaseIterable, Identifiable {
    case all = "All"
    case selected = "Selected"
    case kept = "Kept"

    var id: Self { self }
}
