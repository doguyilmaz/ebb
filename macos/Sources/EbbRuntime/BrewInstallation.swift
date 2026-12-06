public enum BrewInstallation: String, CaseIterable, Identifiable, Sendable {
    case appleSilicon = "/opt/homebrew"
    case intel = "/usr/local"

    public var id: String { rawValue }
    public var executable: String { rawValue + "/bin/brew" }

    public init?(executable: String) {
        guard let value = Self.allCases.first(where: { $0.executable == executable }) else { return nil }
        self = value
    }
}
