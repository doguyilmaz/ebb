import Foundation

public struct BackgroundItem: Sendable, Equatable, Identifiable {
    public let path: String
    public let label: String
    public let executable: String?
    public let scope: BackgroundItemScope
    public let applicationPath: String?
    public let applicationReferences: [BackgroundApplicationReference]
    public let status: BackgroundItemStatus
    public let referencesMultipleApps: Bool
    public var id: String { path }
    public var hasAmbiguousAppAssociation: Bool { applicationReferences.contains { $0.source == .ambiguousIdentifier } }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.path.utf8.elementsEqual(rhs.path.utf8), lhs.label == rhs.label,
              lhs.scope == rhs.scope, lhs.status == rhs.status,
              lhs.applicationReferences == rhs.applicationReferences else { return false }
        switch (lhs.executable, rhs.executable) {
        case (let left?, let right?): return left.utf8.elementsEqual(right.utf8)
        case (nil, nil): return true
        default: return false
        }
    }

    init(path: String, label: String, executable: String?, scope: BackgroundItemScope, status: BackgroundItemStatus, applicationReferences: [BackgroundApplicationReference]? = nil) {
        self.path = path; self.label = label; self.executable = executable; self.scope = scope; self.status = status
        let programApp = executable.flatMap { BackgroundApplicationResolver.applicationPath(in: $0) }
        self.applicationPath = programApp
        let references = applicationReferences ?? programApp.map { [.program(applicationPath: $0)] } ?? []
        self.applicationReferences = references
        let paths = Set(references.compactMap(\.applicationPath).map { Data($0.utf8) })
        referencesMultipleApps = paths.count > 1 ||
            Set(references.compactMap(\.declaredIdentifier)).count > 1
    }
    public var title: String {
        if let applicationPath { return URL(fileURLWithPath: applicationPath).deletingPathExtension().lastPathComponent }
        if !applicationReferences.isEmpty { return label }
        guard let executable else { return label }
        let name = URL(fileURLWithPath: executable).lastPathComponent
        return name.isEmpty ? label : name
    }
}
