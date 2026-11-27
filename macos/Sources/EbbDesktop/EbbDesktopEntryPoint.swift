import SwiftUI

@main
enum EbbDesktopEntryPoint {
    @MainActor static func main() {
        StartupTiming.mark(.entryPoint)
        if #available(macOS 15, *) {
            EbbDesktopApp<WorkspaceWindowSizing.ScreenAware>.main()
        } else if #available(macOS 13, *) {
            EbbDesktopApp<WorkspaceWindowSizing.Centered>.main()
        } else {
            EbbDesktopApp<WorkspaceWindowSizing.SystemDefault>.main()
        }
    }
}
