/// Observed references grouped for one configuration and one app path.
/// This value grants no ownership, selection or service-control authority.
public struct BackgroundApplicationMatch: Sendable {
    public let item: BackgroundItem
    public let references: [BackgroundApplicationReference]
}
