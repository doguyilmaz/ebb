import Foundation
@testable import EbbRuntime

actor BrewCommandRecorder {
    struct Call: Sendable { let executable: String; let arguments: [String]; let environment: [String: String]; let timeout: Double }
    private(set) var calls: [Call] = []
    let responses: [Data]
    let failureAt: Int?
    let holdAt: Int?
    private var held: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var started = false
    init(_ responses: [Data], failureAt: Int? = nil, holdAt: Int? = nil) { self.responses = responses; self.failureAt = failureAt; self.holdAt = holdAt }
    func run(_ executable: String, _ arguments: [String], _ environment: [String: String], _ timeout: Double) async throws -> OwnedProcessOutput {
        let index = calls.count; calls.append(Call(executable: executable, arguments: arguments, environment: environment, timeout: timeout))
        if index == holdAt { started = true; observer?.resume(); observer = nil; await withCheckedContinuation { held = $0 } }
        if index == failureAt { return OwnedProcessOutput(status: 17, output: Data(), diagnostic: "owned fixture failure") }
        return OwnedProcessOutput(status: 0, output: responses[min(index, responses.count - 1)], diagnostic: "")
    }
    func waitUntilHeld() async { if !started { await withCheckedContinuation { observer = $0 } } }
    func release() { held?.resume(); held = nil }
}
