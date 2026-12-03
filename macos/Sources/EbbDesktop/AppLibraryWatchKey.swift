import Foundation

struct AppLibraryWatchKey: Equatable {
    let client: ObjectIdentifier?
    let paths: [String]
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.client == rhs.client && lhs.paths.elementsEqual(rhs.paths, by: FilePathKey.matches)
    }
    static let off = AppLibraryWatchKey(client: nil, paths: [])
}
