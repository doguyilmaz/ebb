import CoreFoundation
import CryptoKit
import Darwin
import Foundation

/// Only fingerprints cross into a review; program arguments and environment values stay local.
struct BackgroundDefinition: Equatable, Sendable {
    let path: String
    let resolved: String
    let label: String
    let program: String
    let disabled: Bool
    let binding: Data
    let invocation: Data

    static func read(_ item: BackgroundItem, home: URL, uid: UInt32) throws -> BackgroundDefinition {
        guard item.scope != .systemDaemons, validLabel(item.label),
              URL(fileURLWithPath: item.path).deletingLastPathComponent().path.utf8.elementsEqual(item.scope.directory(home: home).path.utf8),
              (item.path as NSString).pathExtension.lowercased() == "plist" else { throw BackgroundControlError.unsupported }
        let folded = item.label.lowercased()
        guard folded != "com.apple", !folded.hasPrefix("com.apple."), folded != "com.doguyilmaz.ebb", !folded.hasPrefix("com.doguyilmaz.ebb.") else { throw BackgroundControlError.protectedHelper }
        let parent = URL(fileURLWithPath: item.path).deletingLastPathComponent().resolvingSymlinksInPath().path
        let directory = try BackgroundFileIdentity.read(parent)
        guard directory.mode & S_IFMT == S_IFDIR, directory.mode & 0o022 == 0,
              directory.owner == (item.scope == .userAgents ? uid : 0) else { throw BackgroundControlError.unsupported }
        let file = try BackgroundPlistFile.read(URL(fileURLWithPath: item.path))
        guard file.alias.owner == (item.scope == .userAgents ? uid : 0), file.alias.mode & 0o022 == 0 || file.alias.mode & S_IFMT == S_IFLNK,
              file.target.owner == uid || file.target.owner == 0, file.target.mode & 0o022 == 0, file.target.flags & 0x000a0000 == 0,
              let value = try PropertyListSerialization.propertyList(from: file.data, options: [], format: nil) as? [String: Any],
              value["Label"] as? String == item.label else { throw BackgroundControlError.unsupported }
        let invocation = try BackgroundInvocation.read(value)
        guard item.executable?.utf8.elementsEqual(invocation.program.utf8) == true else { throw BackgroundControlError.staleReview }
        let disabled: Bool
        if let raw = value["Disabled"] {
            guard let number = raw as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { throw BackgroundControlError.unsupported }
            disabled = number.boolValue
        } else { disabled = false }
        guard try BackgroundFileIdentity.read(parent) == directory else { throw BackgroundControlError.configurationChanged }
        let identities = String(describing: file.alias) + String(describing: file.target) + parent + "|" + String(directory.device) + "|" + String(directory.inode) + "|" + String(directory.owner) + "|" + String(directory.mode)
        var binding = Data(identities.utf8); binding.append(file.data)
        return BackgroundDefinition(path: item.path, resolved: file.resolved, label: item.label, program: invocation.program, disabled: disabled, binding: Data(SHA256.hash(data: binding)), invocation: invocation.digest)
    }
    static func validLabel(_ label: String) -> Bool {
        guard (1...255).contains(label.utf8.count), let first = label.first, first.isASCII, first.isLetter || first.isNumber else { return false }
        return label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) }
    }
}
