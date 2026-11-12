struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var hint = ""
    let run: () -> Void
}
