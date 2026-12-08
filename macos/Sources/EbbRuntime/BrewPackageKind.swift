public enum BrewPackageKind: String, Codable, Sendable, CaseIterable {
    case formula, cask
    public var title: String { self == .formula ? "Command line" : "Applications & more" }
}
