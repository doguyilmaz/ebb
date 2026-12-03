import Foundation

public struct ScanState: Codable, Sendable, Equatable {
    public let running: Bool
    public let stopped: Bool?
    public let root: String?
    public let progress: Progress?
    public let error: String?
    public let errorCode: String?

    public init(running: Bool, stopped: Bool? = nil, root: String? = nil, progress: Progress? = nil, error: String? = nil, errorCode: String? = nil) {
        self.running = running
        self.stopped = stopped
        self.root = root
        self.progress = progress
        self.error = error
        self.errorCode = errorCode
    }
}
