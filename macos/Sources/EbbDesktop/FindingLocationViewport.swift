import CoreGraphics

@MainActor
final class FindingLocationViewport {
    struct Position {
        var offset: CGFloat = 0
        var selectedPath: String?
    }

    weak var owner: FindingTargetsCoordinator?
    private var saved: (key: String, position: Position)?

    func position(for key: String) -> Position {
        guard let saved, saved.key == key else { return .init() }
        return saved.position
    }

    func record(_ position: Position, key: String, from coordinator: FindingTargetsCoordinator) {
        guard owner === coordinator else { return }
        saved = (key, position)
    }
}
