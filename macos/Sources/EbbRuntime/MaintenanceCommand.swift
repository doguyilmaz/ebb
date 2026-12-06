struct MaintenanceCommand: Sendable {
    let executable: String
    let arguments: [String]
    var timeoutSeconds: Double = 15
}
