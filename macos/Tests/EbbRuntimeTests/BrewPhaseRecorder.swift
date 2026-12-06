import Foundation
@testable import EbbRuntime

actor BrewPhaseRecorder {
    private(set) var phases: [BrewExecutionPhase] = []
    private(set) var commandCounts: [Int] = []
    let hold: BrewExecutionPhase?
    private var continuation: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var held = false
    init(hold: BrewExecutionPhase? = nil) { self.hold = hold }
    func record(_ phase: BrewExecutionPhase, commands: Int) async {
        phases.append(phase); commandCounts.append(commands)
        if phase == hold {
            held = true; observer?.resume(); observer = nil
            await withCheckedContinuation { continuation = $0 }
        }
    }
    func waitUntilHeld() async { if !held { await withCheckedContinuation { observer = $0 } } }
    func release() { continuation?.resume(); continuation = nil }
}
