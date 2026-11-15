import Foundation

public struct BrewInventory: Equatable, Sendable {
    public let executable: String
    public let packages: [BrewPackage]
    public let readAt: Date
    public let catalogRefreshedAt: Date?
    public var updates: [BrewPackage] { packages.filter { $0.outdated == true && $0.available != "latest" } }
    public static func decode(_ data: Data, executable: String, readAt: Date = Date(), catalogRefreshedAt: Date? = nil) throws -> BrewInventory {
        let document: BrewInventoryDocument
        do { document = try JSONDecoder().decode(BrewInventoryDocument.self, from: data) }
        catch { throw BrewError.invalidInventory }
        let fingerprints: [String: Data]
        do { fingerprints = try BrewMetadataFingerprint.read(data) }
        catch { throw BrewError.invalidInventory }
        let entries = try document.packages().map { entry in
            var value = entry
            guard let digest = fingerprints[value.id] else { throw BrewError.invalidInventory }
            value.metadataDigest = digest
            return value
        }
        guard Set(entries.map(\.id)).count == entries.count else { throw BrewError.invalidInventory }
        return BrewInventory(executable: executable, packages: entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, readAt: readAt, catalogRefreshedAt: catalogRefreshedAt)
    }
}
