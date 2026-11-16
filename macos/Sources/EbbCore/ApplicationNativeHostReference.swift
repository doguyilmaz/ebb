import Foundation

/// A checked browser-registration reference; never removal authority itself.
public struct ApplicationNativeHostReference: Codable, Sendable, Equatable {
    public let browser: String
    public let program: String

    public init(browser: String, program: String) {
        self.browser = browser
        self.program = program
    }
}
