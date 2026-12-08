import Foundation
import AppKit

enum AppFileGroup: String, CaseIterable, Identifiable {
    case support = "Application support"
    case containers = "Containers"
    case preferences = "Preferences"
    case caches = "Caches"
    case webData = "Web data"
    case logs = "Logs and saved state"
    case helpers = "Background helpers"
    case connections = "Browser connections"
    case personalHistory = "Personal history"
    case other = "Other related files"

    var id: String { rawValue }
    var requiresDeliberateSelection: Bool {
        self == .helpers || self == .connections || self == .personalHistory
    }
    var nativeColor: NSColor {
        switch self {
        case .support: EbbTheme.nativePalette[0]
        case .containers: EbbTheme.nativePalette[1]
        case .preferences: EbbTheme.nativePalette[2]
        case .caches: EbbTheme.nativePalette[3]
        case .webData: EbbTheme.nativePalette[5]
        case .logs: EbbTheme.nativePalette[6]
        case .helpers: EbbTheme.nativePalette[4]
        case .connections: EbbTheme.nativePalette[5]
        case .personalHistory: EbbTheme.nativePalette[2]
        case .other: EbbTheme.nativePalette[7]
        }
    }
    var symbol: String {
        switch self {
        case .support: "folder"
        case .containers: "shippingbox"
        case .preferences: "slider.horizontal.3"
        case .caches: "internaldrive"
        case .webData: "globe"
        case .logs: "clock"
        case .helpers: "gearshape.2"
        case .connections: "link"
        case .personalHistory: "clock.arrow.circlepath"
        case .other: "doc"
        }
    }

    static func containing(_ path: String) -> Self {
        containing(URL(fileURLWithPath: path, isDirectory: false))
    }

    static func containing(_ url: URL) -> Self {
        let parts = url.pathComponents
        if parts.dropLast().suffix(4).elementsEqual(["Library", "Application Support", "com.apple.sharedfilelist", "com.apple.LSSharedFileList.ApplicationRecentDocuments"]) {
            return .personalHistory
        }
        if parts.contains("NativeMessagingHosts") { return .connections }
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
