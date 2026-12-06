import EbbCore

struct SourceConnection: Identifiable, Equatable {
    let from: SourceNode
    let to: SourceNode
    let bytes: UInt64
    var id: String { "\(from.id.utf8.count):" + from.id + to.id }
    var path: String? { from.path ?? to.path }
    var label: String { from.sourceTitle + " → " + to.sourceTitle }
}
