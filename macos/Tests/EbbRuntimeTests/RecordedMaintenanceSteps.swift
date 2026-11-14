@testable import EbbRuntime

actor RecordedMaintenanceSteps {
    private(set) var arguments: [[String]] = []
    func record(_ command: MaintenanceCommand) -> Int {
        arguments.append(command.arguments)
        return arguments.count
    }
}
