import Foundation

public struct ApplicationInspectionLocation: Codable, Sendable, Equatable, Identifiable {
    public let path: String
    public let relation: String
    public let shared: Bool
    public let uncertain: Bool
    public let keptBecause: String?
    public let role: String
    public let state: String
    public let bytes: UInt64?
    public let alloc: UInt64?
    public internal(set) var reason: String?
    public let nativeHost: ApplicationNativeHostReference?
    public let containerMetadata: ApplicationContainerMetadata?
    public let launchAgent: ApplicationLaunchAgentReference?
    public let otherApplication: ApplicationRelatedMatch?
    public let observationRevision: String?
    public var id: String { path }
    public var canSelectForRemoval: Bool {
        state == "measured" && bytes != nil && alloc != nil && !shared && !uncertain && otherApplication == nil && (reason?.isEmpty ?? true)
            && nativeHost?.scope != "system" && nativeHost?.historical != true
            && launchAgent?.match != "earlier-path"
            && launchAgent?.match != "program-path"
            && (launchAgent?.match != "verified-earlier" || launchAgent?.registration == "not-registered")
    }

    public init(path: String, relation: String = "", shared: Bool = false, uncertain: Bool = false, keptBecause: String? = nil, role: String, state: String, bytes: UInt64? = nil, alloc: UInt64? = nil, reason: String? = nil, nativeHost: ApplicationNativeHostReference? = nil, containerMetadata: ApplicationContainerMetadata? = nil, launchAgent: ApplicationLaunchAgentReference? = nil, otherApplication: ApplicationRelatedMatch? = nil, observationRevision: String? = nil) {
        self.path = path; self.relation = relation; self.shared = shared; self.uncertain = uncertain; self.keptBecause = keptBecause
        self.role = role; self.state = state; self.bytes = bytes; self.alloc = alloc; self.reason = reason
        self.nativeHost = nativeHost; self.containerMetadata = containerMetadata; self.launchAgent = launchAgent
        self.otherApplication = otherApplication
        self.observationRevision = observationRevision
    }
}
