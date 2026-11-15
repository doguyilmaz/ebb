import Combine
import EbbRuntime
import Foundation

@MainActor
final class AppUpdatesState: ObservableObject, BrewPackageListing {
    @Published var query = "" { didSet { if query != oldValue { rebuild(reset: true) } } }
    @Published var filter: AppUpdateFilter = .updates { didSet { if filter != oldValue { rebuild(reset: true) } } }
    @Published private(set) var listing: [BrewPackage] = []
    @Published private(set) var packages: [BrewPackage] = []
    @Published private(set) var hasInventory = false
    @Published var selectedID: String?
    private(set) var listContext = UUID()
    var position: CGFloat = 0
    private var observation: AnyCancellable?
    var selected: BrewPackage? { listing.first { $0.id == selectedID } ?? listing.first }
    var reportedCount: Int { packages.filter { $0.outdated == true && $0.available != "latest" }.count }

    init(catalog: BrewState) {
        observation = catalog.$inventory.sink { [weak self] inventory in
            guard let self else { return }
            hasInventory = inventory != nil
            packages = inventory?.packages.filter { $0.kind == .cask && $0.cask?.artifactKinds.contains("app") == true } ?? []
            rebuild(reset: false)
        }
    }
    func show(_ id: String) {
        query = ""; filter = .managed
        if listing.contains(where: { $0.id == id }) { selectedID = id }
    }
    func package(at path: String) -> BrewPackage? {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        let matches = packages.filter { $0.cask?.applicationPaths.contains(normalized) == true }
        return matches.count == 1 ? matches.first : nil
    }
    private func rebuild(reset: Bool) {
        if reset { position = 0; listContext = UUID() }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        listing = packages.filter { package in
            (filter == .managed || (package.outdated == true && package.available != "latest")) &&
            (text.isEmpty || ([package.name, package.token, package.summary, package.cask?.bundleVersion ?? ""] + package.installed + [package.available ?? ""] + (package.cask?.applicationPaths ?? [])).contains { $0.localizedCaseInsensitiveContains(text) })
        }
        if !listing.contains(where: { $0.id == selectedID }) { selectedID = listing.first?.id }
    }
}
