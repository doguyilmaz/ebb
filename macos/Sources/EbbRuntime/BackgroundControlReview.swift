import Foundation

public struct BackgroundControlReview: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let item: BackgroundItem
    public var action: BackgroundControlAction { proof.action }
    public var targetProgram: String { proof.definition.program }
    public let before: BackgroundLaunchState
    public let expiresAt: Date
    let proof: BackgroundControlProof
    var definition: BackgroundDefinition { proof.definition }
    init(item: BackgroundItem, proof: BackgroundControlProof, before: BackgroundLaunchState, now: Date = Date()) {
        id = UUID(); self.item = item; self.proof = proof; self.before = before; expiresAt = now.addingTimeInterval(300)
    }
}
