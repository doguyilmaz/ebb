import Darwin
import Foundation

struct ProtectionRule {
    let pattern: String
    private static let escapedCharacters = CharacterSet(charactersIn: "\\*?[]{}")
    private static let wildcardCharacters = CharacterSet(charactersIn: "*?[{")

    static func folderPattern(url: URL, supportsEscaping: Bool) throws -> String {
        let path = url.withUnsafeFileSystemRepresentation { path -> String? in
            guard let path, let resolved = realpath(path, nil) else { return nil }
            defer { free(resolved) }
            return String(validatingCString: resolved)
        }
        guard let path else { throw FolderIssue.unavailableFolder }
        return try folderPattern(path: path, supportsEscaping: supportsEscaping)
    }

    static func folderPattern(path: String, supportsEscaping: Bool) throws -> String {
        guard path.hasPrefix("/"), path.rangeOfCharacter(from: .newlines) == nil else {
            throw FolderIssue.unrepresentablePath
        }
        if path == "/" { return "/**" }
        guard path.rangeOfCharacter(from: escapedCharacters) != nil else { return path + "/**" }
        guard supportsEscaping else { throw FolderIssue.updateEngine }
        var escaped = ""
        for scalar in path.unicodeScalars {
            if escapedCharacters.contains(scalar) { escaped += "\\" }
            escaped.unicodeScalars.append(scalar)
        }
        return escaped + "/**"
    }

    enum FolderIssue: LocalizedError {
        case unavailableFolder, unrepresentablePath, updateEngine

        var errorDescription: String? {
            switch self {
            case .unavailableFolder: "This folder’s location couldn’t be verified. Choose it again."
            case .unrepresentablePath: "Choose an absolute folder path without line breaks."
            case .updateEngine: "Update the engine to protect folder names with special characters."
            }
        }
    }

    var requiresEscapedProtectionSupport: Bool {
        guard pattern.hasSuffix("/**"), pattern != "/**", let folderPath else { return false }
        return pattern != folderPath + "/**"
    }

    var folderPath: String? {
        if pattern == "/**" { return "/" }
        let recursive = pattern.hasSuffix("/**")
        let path = recursive ? String(pattern.dropLast(3)) : pattern
        guard path.hasPrefix("/") || path.hasPrefix("~/") || path == "~" else { return nil }
        var name = ""
        var escaped = false
        for scalar in path.unicodeScalars {
            if escaped {
                guard Self.escapedCharacters.contains(scalar) else { return nil }
                escaped = false
            } else if scalar == "\\" && recursive {
                escaped = true
                continue
            } else if Self.wildcardCharacters.contains(scalar) {
                return nil
            }
            name.unicodeScalars.append(scalar)
        }
        return escaped ? nil : name
    }

    var title: String {
        guard let path = folderPath else { return "Custom pattern" }
        if path == "~" { return "Home folder" }
        if path == "/" { return "This Mac" }
        return (path as NSString).lastPathComponent
    }
}
