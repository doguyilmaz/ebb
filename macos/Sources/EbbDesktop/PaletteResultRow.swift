enum PaletteResultRow {
    case heading(PaletteGroup)
    case command(PaletteCommand)
    static func rows(_ commands: [PaletteCommand]) -> [Self] {
        PaletteGroup.allCases.flatMap { group -> [Self] in
            let entries = commands.filter { $0.group == group }
            return entries.isEmpty ? [] : [.heading(group)] + entries.map(Self.command)
        }
    }
}
