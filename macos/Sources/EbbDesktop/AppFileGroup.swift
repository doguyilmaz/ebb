import Foundation

enum AppFileGroup: String, CaseIterable, Identifiable {
    case support = "Application support"
    case containers = "Containers"
    case preferences = "Preferences"
    case caches = "Caches"
    case webData = "Web data"
    case logs = "Logs and saved state"
    case helpers = "Background helpers"
    case other = "Other related files"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .support: "folder"
        case .containers: "shippingbox"
        case .preferences: "slider.horizontal.3"
        case .caches: "internaldrive"
        case .webData: "globe"
        case .logs: "clock"
        case .helpers: "gearshape.2"
        case .other: "doc"
        }
    }

    static func containing(_ path: String) -> Self {
        let parts = URL(fileURLWithPath: path).pathComponents
        if parts.contains("Application Support") { return .support }
        if parts.contains("Containers") || parts.contains("Group Containers") || parts.contains("Application Scripts") { return .containers }
        if parts.contains("Preferences") { return .preferences }
        if parts.contains("Caches") { return .caches }
        if parts.contains("HTTPStorages") || parts.contains("WebKit") || parts.contains("Cookies") { return .webData }
        if parts.contains("Logs") || parts.contains("Saved Application State") { return .logs }
        if parts.contains("LaunchAgents") { return .helpers }
        return .other
    }
}
