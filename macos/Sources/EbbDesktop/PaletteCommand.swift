struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var hint = ""
    var keywords: [String] = []
    var group: PaletteGroup = .tasks
    let destination: PaletteDestination
}
