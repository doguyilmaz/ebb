import Foundation

@MainActor
final class DelayedLoadingGate: ObservableObject {
    @Published private(set) var isVisible = false
    var delayNanoseconds: UInt64 = 180_000_000
    private var task: Task<Void, Never>?

    func update(loading: Bool) {
        if !loading {
            task?.cancel()
            task = nil
            if isVisible { isVisible = false }
            return
        }
        guard !isVisible, task == nil else { return }
        let delay = delayNanoseconds
        task = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: delay) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            self.task = nil
            self.isVisible = true
        }
    }
}
