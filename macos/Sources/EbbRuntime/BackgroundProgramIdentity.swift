import Darwin
import Foundation

struct BackgroundProgramIdentity: Equatable, Sendable {
    let path: String
    let resolved: String
    let alias: BackgroundFileIdentity
    let target: BackgroundFileIdentity
    static func read(_ path: String, uid: UInt32) throws -> BackgroundProgramIdentity {
        let alias = try BackgroundFileIdentity.read(path)
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let target = try BackgroundFileIdentity.read(resolved)
        guard target.mode & S_IFMT == S_IFREG, target.flags & 0x40000000 == 0, target.mode & 0o022 == 0, target.owner == uid || target.owner == 0,
              FileManager.default.isExecutableFile(atPath: resolved), try BackgroundFileIdentity.read(path) == alias,
              URL(fileURLWithPath: path).resolvingSymlinksInPath().path.utf8.elementsEqual(resolved.utf8) else { throw BackgroundControlError.unsupported }
        return BackgroundProgramIdentity(path: path, resolved: resolved, alias: alias, target: target)
    }
}
