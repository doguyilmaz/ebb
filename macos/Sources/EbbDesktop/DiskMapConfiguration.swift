import EbbCore

struct DiskMapConfiguration: Equatable {
    let root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    let now: Double
    let canGoUp: Bool
    let reduceMotion: Bool
}
