import EbbCore

struct HistoryScanSource: Hashable {
    let root: String
    let identity: String?

    init(_ snapshot: Meta) {
        root = snapshot.root
        identity = snapshot.rootIdentity.flatMap { $0.isEmpty ? nil : $0 }
    }

    func contains(_ snapshot: Meta) -> Bool { self == Self(snapshot) }

    func containsFolder(_ path: String) -> Bool {
        let prefix = root == "/" ? "/" : root + "/"
        guard path.utf8.count > prefix.utf8.count, path.utf8.starts(with: prefix.utf8), !path.utf8.contains(0) else { return false }
        // Keep the spelling recorded by the scanner. Foundation can rewrite
        // /private/tmp to /tmp even when the supplied path is already clean.
        let components = path.utf8.dropFirst(prefix.utf8.count).split(separator: 0x2F, omittingEmptySubsequences: false)
        return components.allSatisfy { !$0.isEmpty && !$0.elementsEqual(".".utf8) && !$0.elementsEqual("..".utf8) }
    }
}
