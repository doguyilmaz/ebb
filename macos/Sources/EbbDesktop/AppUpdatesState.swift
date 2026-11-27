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
    private var inventoryExecutable: String?
    var selected: BrewPackage? { selectedID.flatMap(installedPackage) ?? listing.first }
    var selectedOutsideResults: Bool {
        guard let selectedID else { return false }
        return installedPackage(selectedID) != nil && !listing.contains { $0.id == selectedID }
    }
    var reportedCount: Int { packages.filter { $0.outdated == true && $0.available != "latest" }.count }

    init(catalog: BrewState) {
        observation = catalog.$inventory.sink { [weak self] inventory in
            guard let self else { return }
            let changedInstallation = inventoryExecutable != inventory?.executable
            inventoryExecutable = inventory?.executable
            if changedInstallation { selectedID = nil }
            hasInventory = inventory != nil
            packages = inventory?.packages.filter(\.isApplicationCask) ?? []
            rebuild(reset: changedInstallation)
        }
    }
    func show(_ id: String) {
        guard installedPackage(id) != nil else { return }
        query = ""; filter = .managed
        selectedID = id
    }
    func installedPackage(_ id: String) -> BrewPackage? { packages.first { $0.id == id } }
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
        if let selectedID, reset ? !listing.contains(where: { $0.id == selectedID }) : installedPackage(selectedID) == nil {
            self.selectedID = nil
        }
    }
}

extension BrewPackage {
    var isApplicationCask: Bool { kind == .cask && cask?.artifactKinds.contains("app") == true }
}
