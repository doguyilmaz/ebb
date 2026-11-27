import Foundation

public struct BackgroundItem: Sendable, Equatable, Identifiable {
    public let path: String
    public let label: String
    public let executable: String?
    public let scope: BackgroundItemScope
    public let applicationPath: String?
    public let applicationReferences: [BackgroundApplicationReference]
    public let status: BackgroundItemStatus
    public var id: String { path }
    public var hasAmbiguousAppAssociation: Bool { applicationReferences.contains { $0.source == .ambiguousIdentifier } }

    init(path: String, label: String, executable: String?, scope: BackgroundItemScope, status: BackgroundItemStatus, applicationReferences: [BackgroundApplicationReference]? = nil) {
        self.path = path; self.label = label; self.executable = executable; self.scope = scope; self.status = status
        let programApp = executable.flatMap { BackgroundApplicationResolver.applicationPath(in: $0) }
        self.applicationPath = programApp
        self.applicationReferences = applicationReferences ?? programApp.map { [.program(applicationPath: $0)] } ?? []
    }
    public var title: String {
        if let applicationPath { return URL(fileURLWithPath: applicationPath).deletingPathExtension().lastPathComponent }
        if !applicationReferences.isEmpty { return label }
        guard let executable else { return label }
        let name = URL(fileURLWithPath: executable).lastPathComponent
        return name.isEmpty ? label : name
    }
}
