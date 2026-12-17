#if EBB_UPDATES
import Combine
import Sparkle

@MainActor
final class AppUpdates: ObservableObject {
    private let controller: SPUStandardUpdaterController
    @Published private(set) var available = false
    @Published var automatic: Bool {
        didSet { controller.updater.automaticallyChecksForUpdates = automatic }
    }

    init() {
        let controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
        )
        self.controller = controller
        automatic = controller.updater.automaticallyChecksForUpdates
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$available)
    }

    func check() {
        controller.checkForUpdates(nil)
    }
}
#endif
