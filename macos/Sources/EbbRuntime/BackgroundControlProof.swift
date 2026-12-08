enum BackgroundControlProof: Equatable, Sendable {
    case pause(BackgroundDefinition)
    case resume(BackgroundDefinition, BackgroundProgramIdentity)
    var definition: BackgroundDefinition {
        switch self { case .pause(let value), .resume(let value, _): value }
    }
    var action: BackgroundControlAction { if case .pause = self { .pause } else { .resume } }
}
