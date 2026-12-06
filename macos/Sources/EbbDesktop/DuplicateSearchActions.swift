import EbbCore

struct DuplicateSearchSelection: Equatable {
    static let minimumOptions = [1, 10, 100]

    enum Target: Equatable {
        case all(minimumBytes: UInt64)
        case file(String)

        var minimumBytes: UInt64 {
            if case .all(let bytes) = self { return bytes }
            return 0
        }

        var reference: String? {
            if case .file(let path) = self { return path }
            return nil
        }

        var detail: String {
            switch self {
            case .all(let bytes): "Files at least " + bytes.formatted() + " bytes"
            case .file(let path): "Copies of " + path
            }
        }
    }

    let path: String
    let target: Target

    static func == (lhs: Self, rhs: Self) -> Bool {
        FilePathKey.matches(lhs.path, rhs.path) && lhs.target.minimumBytes == rhs.target.minimumBytes &&
            FilePathKey.matches(lhs.target.reference, rhs.target.reference)
    }

    init(path: String, minimum: Int, reference: String?) {
        self.path = path
        let size = Self.minimumOptions.contains(minimum) ? minimum : 10
        self.target = reference.map(Target.file) ?? .all(minimumBytes: max(UInt64(size) * 1_000_000, 1 << 20))
    }

    init?(_ result: DuplicateResult) {
        path = result.root
        if let reference = result.referencePath {
            target = .file(reference)
        } else if let bytes = result.minSize, bytes >= 1 << 20 {
            target = .all(minimumBytes: bytes)
        } else {
            return nil
        }
    }
}

enum DuplicateSearchSource: Equatable {
    case disk(id: String, root: String, identity: String?)
    case folder(String)

    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case let (.disk(id, root, identity), .disk(otherID, otherRoot, otherIdentity)):
            id == otherID && identity == otherIdentity && FilePathKey.matches(root, otherRoot)
        case let (.folder(path), .folder(other)): FilePathKey.matches(path, other)
        default: false
        }
    }

    func contains(_ path: String) -> Bool {
        switch self {
        case .disk(_, let root, _): DuplicateSearchScope.contains(path, in: root)
        case .folder(let folder): FilePathKey.matches(path, folder)
        }
    }
}

struct DuplicateSearchCommand {
    let selection: DuplicateSearchSelection
    let source: DuplicateSearchSource
    let client: EbbClient
    var resultRevision: Int? = nil
}

struct DuplicateSearchActions {
    let current: DuplicateSearchCommand?
    let repeatLast: DuplicateSearchCommand?
    let optionsDiffer: Bool

    var title: String {
        if optionsDiffer { return "Search with options" }
        if repeatLast != nil { return "Search again" }
        return current?.selection.target.reference != nil ? "Find copies" : "Find duplicates"
    }

    var primary: DuplicateSearchCommand? { optionsDiffer ? current : repeatLast ?? current }
}
