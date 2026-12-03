import EbbCore
import Foundation

extension Target {
    var cleanupFilename: String {
        let bytes = path.utf8
        guard bytes.first == 0x2F else { return path }
        guard bytes.last != 0x2F, let slash = bytes.lastIndex(of: 0x2F) else {
            return (path as NSString).lastPathComponent
        }
        return String(decoding: bytes[bytes.index(after: slash)...], as: UTF8.self)
    }
}
