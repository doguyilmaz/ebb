import Foundation

public struct ApplicationInstallerReceiptReport: Equatable, Sendable {
    public enum Location: String, CaseIterable, Sendable {
        case bundle = "App bundle"
        case metadata = "Info.plist"
    }

    public struct Receipt: Equatable, Sendable {
        public let packageID: String
        public let version: String?
        public let installedAt: Date?
        public let locations: [Location]

        public init(packageID: String, version: String?, installedAt: Date?, locations: [Location]) {
            self.packageID = packageID
            self.version = version
            self.installedAt = installedAt
            self.locations = locations
        }
    }

    public let receipts: [Receipt]
    public let checkedLocations: [Location]
    public let checkedAt: Date
    public var isComplete: Bool { Set(checkedLocations) == Set(Location.allCases) }

    public init(receipts: [Receipt], checkedLocations: [Location], checkedAt: Date) {
        self.receipts = receipts
        self.checkedLocations = checkedLocations
        self.checkedAt = checkedAt
    }
}
