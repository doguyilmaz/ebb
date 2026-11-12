import Combine

@MainActor
final class DuplicateChoices: ObservableObject {
    @Published var kept: [String: String] = [:]
}
