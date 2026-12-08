import Foundation

/// The app attaches to an engine that is already running. An older background
/// service lacks features and checks this app expects, and nothing else says so.
enum OutdatedEngine {
    static let appVersion: String? = Bundle.main.bundleIdentifier?.hasPrefix("com.doguyilmaz.ebb.desktop") == true
        ? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String : nil

    static func version(engine: String?, app: String?) -> String? {
        guard let engine, let app, engine.first?.isNumber == true, app.first?.isNumber == true,
              engine.compare(app, options: .numeric) == .orderedAscending else { return nil }
        return engine
    }

    static func message(version: String) -> String {
        "This Mac is running an older ebb background service (\(version)). Some features and checks in this app are unavailable until you update it."
    }
}
