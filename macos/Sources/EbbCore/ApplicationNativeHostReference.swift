import Foundation

/// A checked browser-registration reference; never removal authority itself.
public struct ApplicationNativeHostReference: Codable, Sendable, Equatable {
    public let browser: String
    public let program: String
    public let scope: String?
    public let historical: Bool?

    public init(browser: String, program: String, scope: String? = nil, historical: Bool? = nil) {
        self.browser = browser
        self.program = program
        self.scope = scope
        self.historical = historical
    }
}
