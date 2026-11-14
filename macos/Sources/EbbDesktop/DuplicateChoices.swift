import Combine
import Foundation

@MainActor
final class DuplicateChoices: ObservableObject {
    @Published var kept: [String: String] = [:]
    var collapsedGroups: Set<String> = []
    var scrollPosition: CGFloat = 0
}
