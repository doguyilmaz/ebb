import EbbCore
import Foundation

/// Reads installer metadata at the selected bundle's exact paths on this Mac.
public actor ApplicationInstallerReceiptReader {
    private typealias Report = ApplicationInstallerReceiptReport

    private struct Entry: Decodable, Hashable {
        let packageID: String
        let version: String?
        let seconds: Int64?

        enum CodingKeys: String, CodingKey {
            case packageID = "pkgid", version = "pkg-version", seconds = "install-time"
        }
    }

    private struct Response: Decodable {
        let path: String
        let entries: [Entry]

        enum CodingKeys: String, CodingKey { case path, entries = "path-info" }
    }

    private enum ReadError: Error { case unavailable, malformed }
    private let query: @Sendable (String) async throws -> Data

    public init() {
        query = { path in
            guard ProcessInfo.processInfo.environment["EBB_SANDBOX"] != "1" else { throw ReadError.unavailable }
            let result = try await OwnedProcessRunner.run(executable: "/usr/sbin/pkgutil", arguments: ["--file-info-plist", path],
                environment: ["PATH": "/usr/bin:/bin", "LC_ALL": "C"], timeout: 2, outputLimit: 131_072)
            guard result.status == 0 else { throw ReadError.unavailable }
            return result.output
        }
    }

    init(query: @escaping @Sendable (String) async throws -> Data) { self.query = query }

    public func read(_ app: ApplicationMetadata) async throws -> ApplicationInstallerReceiptReport {
        let metadata = try LocalApplicationMetadata(app)
        var checked: [Report.Location] = []
        var entries: [Entry: [Report.Location]] = [:]
        for location in Report.Location.allCases {
            try Task.checkCancellation()
            let path = location == .bundle ? app.path : app.path + "/Contents/Info.plist"
            do {
                let data = try await query(path)
                let matches = try decode(data, at: path)
                checked.append(location)
                for entry in Set(matches) { entries[entry, default: []].append(location) }
            } catch {
                try Task.checkCancellation()
                if error is CancellationError { throw error }
            }
        }
        try metadata.validate()
        guard !checked.isEmpty else { throw ReadError.unavailable }
        let receipts = entries.map { entry, locations in
            Report.Receipt(packageID: entry.packageID, version: entry.version,
                           installedAt: entry.seconds.map { Date(timeIntervalSince1970: Double($0)) }, locations: locations)
        }.sorted {
            if $0.packageID != $1.packageID { return $0.packageID < $1.packageID }
            if $0.installedAt != $1.installedAt { return ($0.installedAt ?? .distantPast) > ($1.installedAt ?? .distantPast) }
            return ($0.version ?? "") < ($1.version ?? "")
        }
        return Report(receipts: receipts, checkedLocations: checked, checkedAt: Date())
    }

    private func decode(_ data: Data, at path: String) throws -> [Entry] {
        guard data.count <= 131_072 else { throw ReadError.malformed }
        let response = try PropertyListDecoder().decode(Response.self, from: data)
        guard response.path == path, response.entries.count <= 96,
              response.entries.allSatisfy({ entry in
                  readable(entry.packageID, limit: 255) && (entry.version.map { readable($0, limit: 128) } ?? true) &&
                  (entry.seconds.map { (0...32_503_680_000).contains($0) } ?? true)
              }) else { throw ReadError.malformed }
        return response.entries
    }

    private func readable(_ text: String, limit: Int) -> Bool {
        !text.isEmpty && text.utf8.count <= limit && !text.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}
