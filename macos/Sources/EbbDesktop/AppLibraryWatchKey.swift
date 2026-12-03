import Foundation

struct AppLibraryWatchKey: Equatable {
    let client: ObjectIdentifier?
    let paths: [String]
    var generation: UInt = 0
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.client == rhs.client && lhs.generation == rhs.generation && lhs.paths.elementsEqual(rhs.paths, by: FilePathKey.matches)
    }
    static let off = AppLibraryWatchKey(client: nil, paths: [])
}
