import EbbCore
import Foundation

struct AppInventoryDocument: Encodable, Sendable {
    let formatVersion = "1.0.0"
    let exportedAt: Date
    let scannedAt: String?
    let scanRoot: String?
    let apps: [InstalledApp]
}
