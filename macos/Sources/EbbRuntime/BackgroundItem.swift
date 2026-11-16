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
    init(path: String, label: String, executable: String?, scope: BackgroundItemScope, status: BackgroundItemStatus, applicationPath: String? = nil, applicationReferences: [BackgroundApplicationReference]? = nil) {
        self.path = path; self.label = label; self.executable = executable; self.scope = scope; self.status = status
        self.applicationReferences = applicationReferences ?? executable.flatMap { program in
            BackgroundApplicationResolver.applicationPath(in: program).map { [BackgroundApplicationReference(applicationPath: $0, source: .program)] }
        } ?? []
        self.applicationPath = applicationPath ?? self.applicationReferences.first?.applicationPath
    }
    public var title: String {
        if let applicationPath { return URL(fileURLWithPath: applicationPath).deletingPathExtension().lastPathComponent }
        guard let executable else { return label }
        let name = URL(fileURLWithPath: executable).lastPathComponent
        return name.isEmpty ? label : name
    }
}
