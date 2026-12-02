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
    @Published private(set) var visiblePackages = BrewPackageRows()
    private var installed = BrewPackageRows()
    var packages: [BrewPackage] { installed.packages }
    private var uniqueApplicationPaths: [String: Int] = [:]
    @Published private(set) var hasInventory = false
    @Published var selectedID: String?
    private(set) var listContext = UUID()
    var position: CGFloat = 0
    private var observation: AnyCancellable?
    private var inventoryExecutable: String?
    var selected: BrewPackage? { selectedID.flatMap(installedPackage) ?? listing.first }
    var selectedOutsideResults: Bool {
        guard let selectedID else { return false }
        return installedPackage(selectedID) != nil && visiblePackages.index(of: selectedID) == nil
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
            installed = BrewPackageRows(inventory?.packages.filter(\.isApplicationCask) ?? [])
            uniqueApplicationPaths = Self.uniquePaths(in: packages)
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
    func installedPackage(_ id: String) -> BrewPackage? { installed[id] }
    func package(at path: String) -> BrewPackage? {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        return uniqueApplicationPaths[normalized].map { packages[$0] }
    }

    private static func uniquePaths(in packages: [BrewPackage]) -> [String: Int] {
        var owners: [String: Int] = [:]
        var shared: Set<String> = []
        for (index, package) in packages.enumerated() {
            for path in package.cask?.applicationPaths ?? [] {
                if let previous = owners.updateValue(index, forKey: path), previous != index {
                    shared.insert(path)
                }
            }
        }
        for path in shared { owners.removeValue(forKey: path) }
        return owners
    }
    private func rebuild(reset: Bool, retainSelection: Bool = false) {
        if reset { position = 0; listContext = UUID() }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if filter == .managed && text.isEmpty {
            visiblePackages = installed
        } else {
            visiblePackages = BrewPackageRows(packages.filter { package in
                (filter == .managed || (package.reportsUpdate && updateScope.includes(package))) &&
                (text.isEmpty || ([package.name, package.token, package.summary, package.cask?.bundleVersion ?? ""] + package.installed + [package.available ?? ""] + (package.cask?.applicationPaths ?? [])).contains { $0.localizedCaseInsensitiveContains(text) })
            })
        }
        let candidates = reset && !retainSelection ? visiblePackages : installed
        if let selectedID, candidates.index(of: selectedID) == nil {
            self.selectedID = nil
        }
    }
}

extension BrewPackage {
    var isApplicationCask: Bool { kind == .cask && cask?.artifactKinds.contains("app") == true }
}
