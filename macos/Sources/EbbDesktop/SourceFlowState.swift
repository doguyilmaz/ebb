import Combine
import EbbCore
import Foundation

@MainActor
final class SourceFlowState: ObservableObject {
    @Published private(set) var selectedID: String?
    @Published private(set) var connections: [SourceConnection] = []
    private var graph: SourceGraph?
    private var all: [SourceConnection] = []
    var selected: SourceNode? { graph?.nodes.first { $0.id == selectedID } }
    func replace(_ graph: SourceGraph?) {
        guard self.graph != graph else { return }
        self.graph = graph
        var byID: [String:SourceNode] = [:]
        for node in graph?.nodes ?? [] where (0..<3).contains(node.column) { if byID[node.id] == nil { byID[node.id] = node } }
        all = (graph?.links ?? []).compactMap { link in
            guard let from = byID[link.from], let to = byID[link.to], link.bytes > 0, to.column == from.column+1 else { return nil }
            return SourceConnection(from:from,to:to,bytes:link.bytes)
        }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
        if selected == nil { selectedID = nil }
        updateConnections()
    }
    func select(_ id: String?) {
        let valid = graph?.nodes.contains { $0.id == id } == true ? id : nil
        guard selectedID != valid else { return }
        selectedID = valid; updateConnections()
    }
    private func updateConnections() {
        if let selectedID { connections = all.filter { $0.from.id == selectedID || $0.to.id == selectedID } }
        else { connections = all }
    }
}
