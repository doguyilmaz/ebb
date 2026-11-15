import Foundation

struct ProtectionRule {
    let pattern: String
    private var path: String { pattern.hasSuffix("/**") ? String(pattern.dropLast(3)) : pattern }
    var isFolderRule: Bool { pattern == "/**" || (path.hasPrefix("/") || path.hasPrefix("~/") || path == "~") && !path.contains(where: { "*?[".contains($0) }) }
    var title: String {
        if path == "~" { return "Home folder" }
        if pattern == "/**" || path == "/" { return "This Mac" }
        return isFolderRule ? (path as NSString).lastPathComponent : "Custom pattern"
    }
}
