enum ExplorerMode: String, CaseIterable, Identifiable {
    case sunburst = "Sunburst"
    case treemap = "Treemap"
    case icicle = "Icicle"
    case list = "List"
    case files = "Files"
    var id: Self { self }
    var title: String {
        switch self {
        case .sunburst: "Rings"
        case .treemap: "Blocks"
        case .icicle: "Columns"
        case .list: "List"
        case .files: "Large files"
        }
    }
    var symbol: String {
        switch self {
        case .sunburst: "chart.pie"
        case .treemap: "square.grid.2x2"
        case .icicle: "chart.bar.xaxis"
        case .list: "list.bullet"
        case .files: "doc.on.doc"
        }
    }
}
