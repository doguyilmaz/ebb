import EbbCore

@MainActor
enum PaletteCatalog {
    static func commands(in store: EbbStore, disks: [MountedDisk], query: String) -> [PaletteCommand] {
        var result = WorkspaceQuickAction.allCases.map { action in
            PaletteCommand(id: "action:" + action.rawValue, title: action.title, symbol: action.symbol,
                hint: action.searchHint, keywords: action.searchKeywords, destination: .task(action))
        }
        result += [
            PaletteCommand(id: "app-updates", title: "App updates", symbol: "arrow.down.app", hint: "Review updates for managed apps", keywords: ["update apps", "application updates", "new versions", "upgrade apps"], destination: .appUpdates),
            PaletteCommand(id: "changes", title: "Check for changes", symbol: "arrow.clockwise", hint: "Recheck reported changes", keywords: ["incremental", "rescan", "quick scan"], destination: .changes),
            PaletteCommand(id: "full", title: "Scan everything again", symbol: "internaldrive", hint: "Read every folder again", keywords: ["full scan", "rescan", "all folders"], destination: .fullScan),
            PaletteCommand(id: "choose", title: "Choose a scan location…", symbol: "externaldrive.badge.plus", keywords: ["choose folder", "location", "directory", "cloud", "disk"], destination: .chooseFolder),
            PaletteCommand(id: "help", title: "Help and Full Disk Access", symbol: "questionmark.circle", keywords: ["permissions", "privacy", "access", "support"], destination: .help),
        ]
        result += store.presets.filter { $0.bytes > 0 }.map { preset in
            PaletteCommand(id: "preset:" + preset.id, title: "Review: " + preset.title, symbol: "checklist", hint: DiskFormat.bytes(preset.bytes), destination: .preset(preset.id))
        }
        result += SidebarSection.allCases.map { page in
            PaletteCommand(id: "page:" + page.rawValue, title: page.rawValue, symbol: page.symbol,
                keywords: page.searchKeywords, group: .pages, destination: .page(page))
        }
        result += disks.filter { $0.path != store.status?.last?.root }.map { disk in
            PaletteCommand(id: "disk:" + disk.path, title: "Scan " + disk.name, symbol: "externaldrive",
                hint: DiskFormat.bytes(disk.free) + " free · " + disk.path, group: .disks, destination: .disk(disk.path))
        }
        return PaletteGroup.allCases.flatMap { group in
            result.enumerated().compactMap { index, command -> (Int, Int, PaletteCommand)? in
                guard command.group == group, let score = command.matchScore(query) else { return nil }
                return (score, index, command)
            }.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }.map(\.2)
        }
    }
}
