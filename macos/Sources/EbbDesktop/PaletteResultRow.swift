enum PaletteResultRow {
    case heading(PaletteGroup)
    case command(PaletteCommand)
    static func rows(_ commands: [PaletteCommand]) -> [Self] {
        var rows: [Self] = []
        var previous: PaletteGroup?
        for command in commands {
            if previous != command.group {
                rows.append(.heading(command.group))
                previous = command.group
            }
            rows.append(.command(command))
        }
        return rows
    }
}
