import Combine
import EbbCore

@MainActor
final class PreferencesState: ObservableObject {
    @Published var root = ""
    @Published var threads = 0
    @Published var staleDays = "90"
    @Published var largeFile = "1GB"
    @Published var protect = ""
    @Published var background = true
    @Published var lowSpace = "20"
    @Published var saving = false
    @Published var saved = false
    @Published var saveError: String?
    private var baseline: EbbCore.Settings?

    var protectionPatterns: [String] {
        protect.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var draft: EbbCore.Settings? {
        guard let days = Self.wholeNumber(staleDays, in: 1...3650),
              let space = Self.wholeNumber(lowSpace, in: 0...100_000), (0...64).contains(threads) else { return nil }
        return EbbCore.Settings(root: root, threads: threads, staleDays: days, largeFile: largeFile,
            protect: protectionPatterns, backgroundScans: background, lowSpaceGb: Double(space))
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
        guard !saving, let baseline else { return }
        accept(baseline, force: true); saveError = nil; saved = false
    }

    func accept(_ settings: EbbCore.Settings, force: Bool = false) {
        guard force || !dirty else { return }
        root = settings.root
        threads = settings.threads
        staleDays = String(settings.staleDays)
        largeFile = settings.largeFile
        protect = settings.protect.joined(separator: "\n")
        background = settings.backgroundScans
        lowSpace = String(Int(settings.lowSpaceGb))
        baseline = settings
    }
}
