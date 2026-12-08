import Combine
import EbbCore

@MainActor
final class PreferencesState: ObservableObject {
    @Published var root = ""
    @Published var threads = 0
    @Published var staleDays = ""
    @Published var largeFile = ""
    @Published var protect = ""
    @Published var background = true
    @Published var lowSpace = ""
    @Published var saving = false
    @Published var saved = false
    @Published var saveError: String?
    @Published private(set) var newerSettings: EbbCore.Settings?
    private(set) var baseline: EbbCore.Settings?
    var lastPage: PreferencesPage = .general

    var protectionPatterns: [String] {
        protect.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var draft: EbbCore.Settings? {
        guard let days = Self.wholeNumber(staleDays, in: 1...3650),
              let space = draftLowSpace, (0...64).contains(threads) else { return nil }
        return EbbCore.Settings(root: root, threads: threads, staleDays: days, largeFile: largeFile,
            protect: protectionPatterns, backgroundScans: background, lowSpaceGb: space)
    }
    var dirty: Bool { baseline != nil && baseline != draft }

    func addProtection(_ pattern: String) {
        guard !protectionPatterns.contains(pattern) else { return }
        protect += (protect.isEmpty ? "" : "\n") + pattern
    }

    func removeProtection(_ pattern: String) {
        var patterns = protectionPatterns
        guard let index = patterns.firstIndex(of: pattern) else { return }
        patterns.remove(at: index); protect = patterns.joined(separator: "\n")
    }

    func discardChanges() {
        guard !saving, let current = newerSettings ?? baseline else { return }
        accept(current, force: true); saveError = nil; saved = false
    }

    func accept(_ settings: EbbCore.Settings, force: Bool = false) {
        guard force || !dirty else {
            let incoming = baseline == settings ? nil : settings
            if newerSettings != incoming { newerSettings = incoming }
            return
        }
        root = settings.root
        threads = settings.threads
        staleDays = String(settings.staleDays)
        largeFile = settings.largeFile
        protect = settings.protect.joined(separator: "\n")
        background = settings.backgroundScans
        lowSpace = Self.lowSpaceText(settings.lowSpaceGb)
        baseline = settings
        newerSettings = nil
    }

    func updateDraftFromSaved() {
        guard !saving, let baseline, let latest = newerSettings else { return }
        let added = protectionPatterns.filter { !baseline.protect.contains($0) }
        let removed = Set(baseline.protect).subtracting(protectionPatterns)
        if root == baseline.root { root = latest.root }
        if threads == baseline.threads { threads = latest.threads }
        if Self.wholeNumber(staleDays, in: 1...3650) == baseline.staleDays { staleDays = String(latest.staleDays) }
        if largeFile == baseline.largeFile { largeFile = latest.largeFile }
        if background == baseline.backgroundScans { background = latest.backgroundScans }
        if draftLowSpace == baseline.lowSpaceGb { lowSpace = Self.lowSpaceText(latest.lowSpaceGb) }
        if latest.protect != baseline.protect {
            let current = latest.protect.filter { !removed.contains($0) }
            protect = (current + added.filter { !current.contains($0) }).joined(separator: "\n")
        }
        self.baseline = latest
        newerSettings = nil
        saveError = nil
        saved = false
    }

    var draftLowSpace: Double? {
        if let value = baseline?.lowSpaceGb, lowSpace == Self.lowSpaceText(value) { return value }
        return Self.wholeNumber(lowSpace, in: 0...100_000).map(Double.init)
    }

    static func lowSpaceText(_ value: Double) -> String {
        Int(exactly: value).map(String.init) ?? String(value)
    }
}
