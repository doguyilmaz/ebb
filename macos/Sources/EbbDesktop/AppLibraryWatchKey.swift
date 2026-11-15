import Foundation

struct AppLibraryWatchKey: Equatable {
    let client: ObjectIdentifier?
    let paths: [String]
    static let off = AppLibraryWatchKey(client: nil, paths: [])
}
