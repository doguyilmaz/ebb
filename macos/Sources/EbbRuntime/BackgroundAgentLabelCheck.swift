import Darwin
import Foundation

/// Observe configuration files in the two LaunchAgent folders before sending
/// a command addressed by label. This check does not identify a loaded job.
enum BackgroundAgentLabelCheck {
    static func verify(_ definition: BackgroundDefinition, directories: [URL]) throws {
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        var observations: [(String, BackgroundFileIdentity?)] = []
        var conflict: String?
        var incomplete = false
        for directory in directories {
            try Task.checkCancellation()
            do {
                let parent = directory.deletingLastPathComponent().path
                guard let parentIdentity = try BackgroundFileIdentity.readIfPresent(parent), parentIdentity.mode & S_IFMT == S_IFDIR else {
                    throw BackgroundControlError.labelCheckIncomplete
                }
                let before = try BackgroundFileIdentity.readIfPresent(directory.path)
                observations.append((directory.path, before))
                guard let before else {
                    observations.append((parent, parentIdentity))
                    continue
                }
                guard before.mode & S_IFMT == S_IFDIR, before.flags & 0x40000000 == 0 else {
                    throw BackgroundControlError.labelCheckIncomplete
                }
                var remaining = 1_048_576
                let result = try BackgroundDirectory.entries(at: directory, limit: 256, deadline: deadline, expected: before) { descriptor, name in
                    let path = directory.appendingPathComponent(name).path
                    guard !path.utf8.elementsEqual(definition.path.utf8) else { return }
                    do {
                        guard let bytes = try BackgroundPlistFile.controlBytes(in: descriptor, named: name, limit: min(65_536, remaining)) else { return }
                        remaining -= bytes.count
                        let plist = try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil) as? [String: Any]
                        if plist?["Label"] as? String == definition.label {
                            conflict = min(conflict ?? path, path)
                        }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        incomplete = true
                    }
                }
                if result.limited { incomplete = true }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                incomplete = true
            }
        }
        try Task.checkCancellation()
        do {
            for (path, identity) in observations where try BackgroundFileIdentity.readIfPresent(path) != identity {
                throw BackgroundControlError.labelCheckIncomplete
            }
        } catch {
            throw BackgroundControlError.labelCheckIncomplete
        }
        if let conflict { throw BackgroundControlError.duplicateLabel(conflict) }
        if incomplete { throw BackgroundControlError.labelCheckIncomplete }
    }
}
