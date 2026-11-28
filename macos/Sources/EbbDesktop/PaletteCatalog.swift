import EbbCore
import Foundation

@MainActor
enum PaletteCatalog {
    static let appUpdates = PaletteCommand(id: "app-updates", title: "App updates", symbol: "arrow.down.app",
        hint: "Review updates for managed apps", keywords: ["update apps", "application updates", "new versions", "upgrade apps"], destination: .appUpdates)
    static let similarImages = PaletteCommand(id: "similar-images", title: DuplicateMode.images.title, symbol: "photo.on.rectangle",
        hint: "Compare photos against a reference image", keywords: ["compare photos", "similar photos", "visual image comparison"], destination: .duplicateMode(.images))
    static let similarPDFs = PaletteCommand(id: "similar-pdfs", title: DuplicateMode.pdfs.title, symbol: "doc.on.doc",
        hint: "Compare PDF pages against a reference file", keywords: ["compare pdfs", "compare pdf pages", "similar pdf documents"], destination: .duplicateMode(.pdfs))
    static let appLeftBehind = PaletteCommand(id: "app-left-behind", title: "Files left behind by apps", symbol: "shippingbox",
        hint: "Review files from earlier installations", keywords: ["removed apps", "uninstalled apps", "left behind", "find files left behind", "earlier app files"], destination: .appLeftBehind)
    static let brewUpdates = PaletteCommand(id: "homebrew-updates", title: "Homebrew updates", symbol: "shippingbox",
        hint: "See which installed packages have updates", keywords: ["brew updates", "update homebrew packages", "upgrade brew packages"], destination: .brewUpdates)
    static let settings = PaletteCommand(id: "open-settings", title: "Open Settings", symbol: SidebarSection.settings.symbol,
        hint: "Change scan and cleanup preferences", keywords: SidebarSection.settings.searchKeywords, destination: .page(.settings))

    static func commands(in store: EbbStore, disks: DiskShortcuts?, query: String, taskGroup: QuickActionGroup? = nil) -> [PaletteCommand] {
        let source = SavedScanSource(store: store)
        let needsLocation = store.savedLocationNeedsChoice
        let matchQuery = PaletteCommand.normalizedMatchQuery(query)
        let hasQuery = !matchQuery.isEmpty
        func task(_ action: WorkspaceQuickAction) -> PaletteCommand {
            PaletteCommand(id: "action:" + action.rawValue, title: action.title, symbol: action.symbol,
                hint: action.searchHint, keywords: action.searchKeywords, destination: .task(action))
        }
        var result = [PaletteCommand]()
        if !hasQuery, let taskGroup {
            result += taskGroup.actions.map(task)
            result += taskGroup.relatedCommands
        }
        result += WorkspaceQuickAction.allCases.map(task)
        result += [
            appUpdates,
            PaletteCommand(id: "changes", title: "Check for changes", symbol: "arrow.clockwise",
                hint: needsLocation ? "Choose a location to resume scanning" : source.scan.map { "Check changed folders in " + $0.root } ?? "Choose a location to scan first",
                keywords: ["incremental", "rescan", "quick scan"], destination: source.scan == nil ? .chooseFolder : .changes(source)),
            PaletteCommand(id: "full", title: "Scan every folder again", symbol: "internaldrive",
                hint: needsLocation ? "Choose a location to resume scanning" : source.scan.map { "Read every folder in " + $0.root } ?? "Choose a location to scan first",
                keywords: ["full scan", "rescan", "all folders", "scan everything again"], destination: .fullScan(source)),
            PaletteCommand(id: "choose", title: "Choose a scan location…", symbol: "externaldrive.badge.plus", keywords: ["choose folder", "location", "directory", "cloud", "disk"], destination: .chooseFolder),
            PaletteCommand(id: "help", title: "Help and Full Disk Access", symbol: "questionmark.circle", keywords: ["permissions", "privacy", "access", "support"], destination: .help),
        ]
        if hasQuery || taskGroup != nil {
            result += [similarImages, similarPDFs, appLeftBehind, brewUpdates, settings]
        }
        result += store.presets.filter { $0.bytes > 0 }.map { preset in
            PaletteCommand(id: "preset:" + preset.id, title: "Review: " + preset.title, symbol: "checklist", hint: DiskFormat.bytes(preset.bytes), destination: .preset(preset.id))
        }
        result += SidebarSection.ordered.map { page in
            PaletteCommand(id: "page:" + page.rawValue, title: page.rawValue, symbol: page.symbol,
                keywords: page.searchKeywords, group: .pages, destination: .page(page))
        }
        if let disks, disks.owner === store.client {
            result += disks.rows.map { disk in
                let identity = disks.identity(for: disk)
                let source = StoragePickerSource.disk(disk)
                return PaletteCommand(id: "disk:" + disk.path + "\0" + (identity ?? ""), title: (identity == nil ? "Choose " : "Scan ") + disk.name,
                    symbol: source.symbol, hint: source.summary + " · " + disk.path, group: .disks, destination: .disk(disk, disks))
            }
        }
        var unique: Set<String> = []
        let ranked = result.enumerated().compactMap { index, command -> (score: Int, index: Int, command: PaletteCommand)? in
            guard unique.insert(command.id).inserted, let score = command.matchScore(normalizedQuery: matchQuery) else { return nil }
            return (score, index, command)
        }.sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }.map(\.command)
        let groups = Dictionary(grouping: ranked, by: \.group)
        var seen: Set<PaletteGroup> = []
        return ranked.flatMap { command in
            seen.insert(command.group).inserted ? groups[command.group, default: []] : []
        }
    }
}
