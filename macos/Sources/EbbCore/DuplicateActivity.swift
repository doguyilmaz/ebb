import Foundation

public struct DuplicateActivity: Codable, Sendable, Equatable {
    public let running: Bool
    public let stopped: Bool
    public let progress: DuplicateProgress?
    public let error: String?

    public init(running: Bool = false, stopped: Bool = false, progress: DuplicateProgress? = nil, error: String? = nil) {
        self.running = running
        self.stopped = stopped
        self.progress = progress
        self.error = error
    }

    public var state: DuplicatesState { DuplicatesState(running: running, stopped: stopped, progress: progress, error: error) }
}
