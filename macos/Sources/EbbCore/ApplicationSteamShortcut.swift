public struct ApplicationSteamShortcut: Codable, Sendable, Equatable {
    public let appId: String
    public let manifestPath: String?
    public let gamePath: String?
    public let libraryCheck: String?

    public init(appId: String, manifestPath: String? = nil, gamePath: String? = nil, libraryCheck: String? = nil) {
        self.appId = appId
        self.manifestPath = manifestPath
        self.gamePath = gamePath
        self.libraryCheck = libraryCheck
    }
}
