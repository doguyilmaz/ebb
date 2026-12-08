import Foundation

/// File records from a scan can carry different UTF-8 spellings for the same
/// visible text. Keep the original spelling all the way to the engine request.
struct FilePathKey: Hashable, Comparable, Sendable {
    let path: String

    var encodedSpelling: String {
        let literal = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/._~-")
        return path.addingPercentEncoding(withAllowedCharacters: literal) ?? path
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.path.utf8.elementsEqual(rhs.path.utf8)
    }

    static func matches(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (let lhs?, let rhs?): lhs.utf8.elementsEqual(rhs.utf8)
        case (nil, nil): true
        default: false
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.path.utf8.lexicographicallyPrecedes(rhs.path.utf8)
    }

    func hash(into hasher: inout Hasher) {
        var path = path
        path.withUTF8 { hasher.combine(bytes: .init($0)) }
    }
}

struct FilePathSet: ExpressibleByArrayLiteral, Equatable, Sendable {
    private(set) var keys: Set<FilePathKey>

    init(_ paths: some Sequence<String>) {
        keys = Set(paths.lazy.map(FilePathKey.init))
    }

    init(arrayLiteral paths: String...) { self.init(paths) }
    private init(keys: Set<FilePathKey>) { self.keys = keys }

    var count: Int { keys.count }
    var isEmpty: Bool { keys.isEmpty }
    func sortedPaths() -> [String] { keys.sorted().map(\.path) }
    func contains(_ path: String) -> Bool { keys.contains(.init(path: path)) }
    mutating func insert(_ path: String) { keys.insert(.init(path: path)) }
    mutating func remove(_ path: String) { keys.remove(.init(path: path)) }
    mutating func removeAll() { keys.removeAll() }
    mutating func formUnion(_ other: Self) { keys.formUnion(other.keys) }
    mutating func subtract(_ other: Self) { keys.subtract(other.keys) }
    func subtracting(_ other: Self) -> Self { Self(keys: keys.subtracting(other.keys)) }
    func intersection(_ other: Self) -> Self { Self(keys: keys.intersection(other.keys)) }
    func isSubset(of other: Self) -> Bool { keys.isSubset(of: other.keys) }
}
