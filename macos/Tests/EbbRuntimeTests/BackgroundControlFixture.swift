import Darwin
import Foundation
@testable import EbbRuntime

enum BackgroundControlFixture {
    static func root() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-helper-control-" + UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Library/LaunchAgents"), withIntermediateDirectories: true)
        return url
    }
    static func write(_ root: URL, label: String = "org.example.helper", name: String = "helper", program: String? = nil, disabled: Bool = false) throws -> BackgroundItem {
        let executable = program ?? root.appendingPathComponent("Owned Helper").path
        if program == nil {
            try Data("fixture only · never executed".utf8).write(to: URL(fileURLWithPath: executable))
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable)
        }
        let value: [String: Any] = ["Label": label, "ProgramArguments": [executable, "private-argument-fixture"], "EnvironmentVariables": ["PRIVATE_TOKEN": "private-environment-fixture"], "Disabled": disabled]
        let path = root.appendingPathComponent("Library/LaunchAgents/" + name + ".plist")
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0).write(to: path)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
        return BackgroundItem(path: path.path, label: label, executable: executable, scope: .userAgents, status: .targetFound)
    }
}
