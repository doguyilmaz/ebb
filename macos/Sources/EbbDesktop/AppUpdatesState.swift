import Combine
import EbbRuntime
import Foundation

@MainActor
final class AppUpdatesState: ObservableObject, BrewPackageListing {
    @Published var query = "" { didSet { if query != oldValue { rebuild(reset: true) } } }
    @Published var filter: AppUpdateFilter = .updates {
        didSet {
            guard filter != oldValue else { return }
            if filter == .managed { updateScope = .all }
            rebuild(reset: true, retainSelection: true)
        }
    }
    @Published private(set) var updateScope: BrewUpdateScope = .all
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
    private(set) var updateCounts: BrewUpdateCounts?
    var reportedCount: Int { updateCounts?.reported ?? 0 }

    init(catalog: BrewState) {
        observation = catalog.$inventory.sink { [weak self] inventory in
            guard let self else { return }
            let changedInstallation = inventoryExecutable != inventory?.executable
            inventoryExecutable = inventory?.executable
            if changedInstallation { selectedID = nil }
            hasInventory = inventory != nil
            packages = inventory?.packages.filter(\.isApplicationCask) ?? []
            updateCounts = inventory.map { _ in BrewUpdateCounts(packages) }
            rebuild(reset: changedInstallation)
        }
    }

    func showUpdates(_ scope: BrewUpdateScope) {
        guard filter != .updates || updateScope != scope else { return }
        updateScope = scope
        if filter == .updates { rebuild(reset: true, retainSelection: true) }
        else { filter = .updates }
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
    private func rebuild(reset: Bool, retainSelection: Bool = false) {
        if reset { position = 0; listContext = UUID() }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        listing = packages.filter { package in
            (filter == .managed || (package.reportsUpdate && updateScope.includes(package))) &&
            (text.isEmpty || ([package.name, package.token, package.summary, package.cask?.bundleVersion ?? ""] + package.installed + [package.available ?? ""] + (package.cask?.applicationPaths ?? [])).contains { $0.localizedCaseInsensitiveContains(text) })
        }
        let candidates = reset && !retainSelection ? listing : packages
        if let selectedID, !candidates.contains(where: { $0.id == selectedID }) {
            self.selectedID = nil
        }
    }
}

extension BrewPackage {
    var isApplicationCask: Bool { kind == .cask && cask?.artifactKinds.contains("app") == true }
}
