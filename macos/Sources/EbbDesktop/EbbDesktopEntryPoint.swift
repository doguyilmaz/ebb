import SwiftUI

@main
enum EbbDesktopEntryPoint {
    @MainActor static func main() {
        StartupTiming.mark(.entryPoint)
        EbbAppIdentity.importPreferencesIfNeeded(for: Bundle.main.bundleIdentifier)
        if #available(macOS 15, *) {
            EbbDesktopApp<WorkspaceWindowSizing.ScreenAware>.main()
        } else if #available(macOS 13, *) {
            EbbDesktopApp<WorkspaceWindowSizing.Centered>.main()
        } else {
            EbbDesktopApp<WorkspaceWindowSizing.SystemDefault>.main()
        }
    }
}
