import AppKit
import SwiftUI

enum WorkspaceWindowSizing {
    static let minimum = CGSize(width: 1200, height: 740)
    static let preferred = CGSize(width: 1380, height: 900)

    static func preferredSize(in available: CGSize) -> CGSize {
        CGSize(width: min(preferred.width, max(minimum.width, available.width - 40)),
               height: min(preferred.height, max(minimum.height, available.height - 60)))
    }

    @available(macOS 15, *)
    enum ScreenAware: WorkspaceWindowPlacement {
        static func apply(to scene: WorkspaceWindowScene) -> some Scene {
            scene.defaultWindowPlacement { _, context in
                WindowPlacement(.center, size: preferredSize(in: context.defaultDisplay.visibleRect.size))
            }
        }
    }

    @available(macOS 13, *)
    enum Centered: WorkspaceWindowPlacement {
        static func apply(to scene: WorkspaceWindowScene) -> some Scene {
            let size = NSScreen.main.map { preferredSize(in: $0.visibleFrame.size) } ?? preferred
            return scene.defaultSize(size)
                .defaultPosition(.center)
        }
    }

    enum SystemDefault: WorkspaceWindowPlacement {
        static func apply(to scene: WorkspaceWindowScene) -> some Scene { scene }
    }
}
