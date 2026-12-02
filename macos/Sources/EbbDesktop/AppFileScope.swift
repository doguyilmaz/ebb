enum AppFileScope: String, CaseIterable, Identifiable {
    case all = "All"
    case selected = "Selected"
    case kept = "Protected"

    var id: Self { self }
}
