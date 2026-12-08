import Darwin
import EbbRuntime
import Foundation
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
enum BackgroundWorkspaceFixture {
    static func inventory(count: Int = 60, long: Bool = false) -> BackgroundInventorySnapshot {
        let items = (0..<count).map { index in BackgroundItem(path: "/owned/Library/LaunchAgents/org.example.helper-\(index).plist", label: "org.example.helper-\(index)", executable: "/Applications/" + (long && index == 0 ? String(repeating: "Archive workspace 東京 ", count: 12) : "Studio \(index)") + ".app/Contents/MacOS/Helper", scope: index % 3 == 2 ? .systemDaemons : .userAgents, status: index % 5 == 0 ? .targetUnavailable : .targetFound) }
        return BackgroundInventorySnapshot(items: items, unreadableSources: [], limited: false, checkedAt: Date(timeIntervalSince1970: 1_794_700_000))
    }
    static func launch(loaded: Bool = true, allowed: Bool = true) -> BackgroundLaunchState { BackgroundLaunchState(loaded: loaded, startupAllowed: allowed, checkedAt: Date(), registration: loaded ? Data([1]) : nil) }
    static func review(_ action: BackgroundControlAction, _ item: BackgroundItem) -> BackgroundControlReview {
        let definition = BackgroundDefinition(path: item.path, resolved: item.path, label: item.label, program: item.executable ?? "/owned/helper", disabled: false, binding: Data([1]), invocation: Data([2]))
        let file = BackgroundFileIdentity(stat())
        let target = BackgroundProgramIdentity(path: definition.program, resolved: definition.program, alias: file, target: file)
        return BackgroundControlReview(item: item, proof: action == .pause ? .pause(definition) : .resume(definition, target), before: launch())
    }
    static func state(_ inventory: BackgroundInventorySnapshot) -> BackgroundItemsState {
        BackgroundItemsState(read: { inventory }, check: { _ in launch() }, prepare: { review($0, $1) }, perform: { value in launch(loaded: value.action == .resume, allowed: value.action == .resume) })
    }
}
