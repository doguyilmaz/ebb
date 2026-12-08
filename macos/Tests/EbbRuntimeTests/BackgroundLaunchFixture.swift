import Darwin
import Foundation
@testable import EbbRuntime

actor BackgroundLaunchFixture {
    struct Call: Sendable { let arguments: [String]; let environment: [String: String] }
    private(set) var calls: [Call] = []
    private var disabled: Bool
    private var loaded: Bool
    private let item: BackgroundItem
    private let uid: UInt32
    private let failCommand: String?
    private let holdCommand: String?
    private var hold: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var didHold = false
    private var programOverride: String?
    private var context = "Aqua"
    private var ignoreMutation = false

    init(item: BackgroundItem, disabled: Bool = false, loaded: Bool = true, failCommand: String? = nil, holdCommand: String? = nil, uid: UInt32 = getuid()) {
        self.item = item; self.disabled = disabled; self.loaded = loaded; self.failCommand = failCommand; self.holdCommand = holdCommand; self.uid = uid
    }
    func replaceProgram(_ value: String) { programOverride = value }
    func setContext(_ value: String) { context = value }
    func ignoreChanges() { ignoreMutation = true }
    func waitUntilHeld() async { if !didHold { await withCheckedContinuation { observer = $0 } } }
    func release() { hold?.resume(); hold = nil }
    func run(_ executable: String, _ arguments: [String], _ environment: [String: String], _ timeout: Double) async throws -> OwnedProcessOutput {
        calls.append(Call(arguments: arguments, environment: environment))
        if arguments.first == holdCommand {
            didHold = true; observer?.resume(); observer = nil
            await withCheckedContinuation { hold = $0 }
        }
        if arguments.first == failCommand { return OwnedProcessOutput(status: 17, output: Data("private stdout fixture".utf8), diagnostic: "private stderr fixture") }
        let data: Data
        switch arguments.first {
        case "manageruid": data = Data((String(uid) + "\n").utf8)
        case "managername": data = Data((context + "\n").utf8)
        case "print-disabled": data = Data(("disabled services = {\n\t\"" + item.label + "\" => " + (disabled ? "true" : "false") + "\n}\n").utf8)
        case "list":
            if !loaded { return OwnedProcessOutput(status: 113, output: Data(), diagnostic: "not found fixture") }
            let executable = programOverride ?? item.executable!
            data = try PropertyListSerialization.data(fromPropertyList: ["Label": item.label, "Program": executable, "ProgramArguments": [executable, "private-argument-fixture"], "EnvironmentVariables": ["PRIVATE_TOKEN": "private-environment-fixture"], "PID": 12345], format: .binary, options: 0)
        case "disable": if !ignoreMutation { disabled = true }; data = Data()
        case "enable": if !ignoreMutation { disabled = false }; data = Data()
        case "bootout": if !ignoreMutation { loaded = false }; data = Data()
        case "bootstrap": if !ignoreMutation { loaded = true }; data = Data()
        default: return OwnedProcessOutput(status: 91, output: Data(), diagnostic: "unexpected owned fixture command")
        }
        return OwnedProcessOutput(status: 0, output: data, diagnostic: "")
    }
}
