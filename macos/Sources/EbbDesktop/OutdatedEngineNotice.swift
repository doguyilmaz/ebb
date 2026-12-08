import SwiftUI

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
}

struct OutdatedEngineNotice: View {
    let version: String
    let canUpdate: Bool
    let update: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(EbbTheme.orange)
            Text("This Mac is running an older ebb background service (\(version)). Some features and checks in this app are unavailable until you update it.")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Button("Update service…", action: update).disabled(!canUpdate)
                .help("Review the change before the background service is replaced with this app's version")
        }.padding(.horizontal, 24).padding(.vertical, 8)
            .background(EbbTheme.orange.opacity(0.12))
            .overlay(alignment: .bottom) { WorkspaceDivider() }
            .accessibilityElement(children: .contain)
    }
}
