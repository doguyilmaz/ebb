import SwiftUI

@MainActor
protocol WorkspaceWindowPlacement {
    associatedtype PlacedScene: Scene

    static func apply(to scene: WorkspaceWindowScene) -> PlacedScene
}
