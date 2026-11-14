import EbbCore

enum FindingLocationsPhase {
    case loading([Target])
    case ready([Target])
    case failed([Target], String)

    var rows: [Target] {
        switch self { case .loading(let rows), .ready(let rows), .failed(let rows, _): rows }
    }
    var isLoading: Bool { if case .loading = self { true } else { false } }
    var isReady: Bool { if case .ready = self { true } else { false } }
}
