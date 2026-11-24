import AppKit

@MainActor
public enum BrewRunningApplications {
    public static func snapshot() -> [BrewRunningApplication] {
        collect()
    }

    public nonisolated static func collect() -> [BrewRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.map { app in
            BrewRunningApplication(path: app.bundleURL?.path, executablePath: app.executableURL?.path, bundleID: app.bundleIdentifier, name: app.localizedName ?? "Application")
        }
    }
}
