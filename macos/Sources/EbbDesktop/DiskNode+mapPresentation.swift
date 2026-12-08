import EbbCore

extension DiskNode {
    var isMapSummary: Bool { kind == 3 || kind == 4 }
    var mapTitle: String { kind == 3 ? "Other items" : name }
}
