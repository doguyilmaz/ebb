import Foundation

public struct ApplicationInspection: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let path: String
    public let state: String
    public let created: String
    public let expires: String
    public let progress: Progress?
    public let report: ApplicationInspectionReport?
    public let error: String?
    public let errorCode: String?
    public var isTerminal: Bool { ["ready", "cancelled", "failed", "expired"].contains(state) }

    public init(id: String, path: String, state: String, created: String, expires: String, progress: Progress? = nil, report: ApplicationInspectionReport? = nil, error: String? = nil, errorCode: String? = nil) {
        self.id = id; self.path = path; self.state = state; self.created = created; self.expires = expires
        self.progress = progress; self.report = report; self.error = error
        self.errorCode = errorCode
    }
}
