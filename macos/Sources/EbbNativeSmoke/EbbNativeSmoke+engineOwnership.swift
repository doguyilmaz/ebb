import Darwin
import EbbCore
import EbbRuntime
import Foundation

extension EbbNativeSmoke {
    @MainActor
    static func checkConcurrentEngineLaunches(environment: [String: String]) async throws {
        guard let helper = environment["NATIVE_SMOKE_ENGINE"] else {
            print("skip  concurrent native startup requires NATIVE_SMOKE_ENGINE from an app bundle")
            return
        }
        let bundle = URL(fileURLWithPath: helper).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard bundle.pathExtension == "app" else {
            print("skip  concurrent native startup requires a packaged app helper")
            return
        }
        for round in 0..<5 {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-launch-ownership-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            var environment = environment
            environment["EBB_HOME"] = home.path
            environment["EBB_SANDBOX"] = "1"
            let initialPort = try unusedEnginePort()
            environment["EBB_PORT"] = String(initialPort)
            if round >= 2 {
                let state = home.appendingPathComponent(".local/state/ebb")
                try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
                let stale: [String: Any] = ["pid": 999999, "port": initialPort, "version": "0.8.5", "daemon": false]
                try JSONSerialization.data(withJSONObject: stale).write(to: state.appendingPathComponent("server.json"))
            }
            let first = EngineLauncher(bundleURL: bundle, environment: environment)
            if round % 2 == 1 { environment["EBB_PORT"] = String(try unusedEnginePort()) }
            let second = EngineLauncher(bundleURL: bundle, environment: environment)
            do {
                async let firstConnection = first.connect()
                async let secondConnection = second.connect()
                let clients = try await (firstConnection, secondConnection)
                let ownerships = [first.ownership, second.ownership]
                try check(ownerships.filter { $0 == .launchedByApp }.count == 1 && ownerships.filter { $0 == .reusedExisting }.count == 1,
                          "Concurrent native launchers did not agree on one owned helper and one reused connection")
                let reused = first.ownership == .reusedExisting ? first : second
                let owner = first.ownership == .launchedByApp ? first : second
                let ownerClient = first.ownership == .launchedByApp ? clients.0 : clients.1
                let reusedClient = first.ownership == .reusedExisting ? clients.0 : clients.1
                let health: Health = try await ownerClient.get("/health")
                try check(health.capabilities?.contains("engine-owner-v1") == true, "The packaged engine has no shared startup ownership contract")
                let _: Status = try await ownerClient.get("/status")
                let _: Status = try await reusedClient.get("/status")
                let reconnected = try await owner.connect()
                try check(owner.ownership == .launchedByApp, "Owned reconnect relabelled or stopped its own helper")
                let _: Status = try await reconnected.get("/status")
                await reused.stop()
                let _: Status = try await ownerClient.get("/status")
                await owner.stop()
                try check(owner.ownership == .none, "The owned concurrent helper did not finish normal shutdown")
                try check(!FileManager.default.fileExists(atPath: home.appendingPathComponent(".local/state/ebb/server.json").path),
                          "Concurrent helper shutdown left its discovery record")
                try FileManager.default.removeItem(at: home)
            } catch {
                await first.stop()
                await second.stop()
                if first.ownership == .none && second.ownership == .none { try? FileManager.default.removeItem(at: home) }
                throw error
            }
        }
        print("ok    concurrent native launchers share one helper; reused quit preserves its owner")
    }

    private static func unusedEnginePort() throws -> Int {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw failure("Could not reserve a fixture port") }
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else { throw failure("Could not bind the fixture port") }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let read = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        guard read == 0 else { throw failure("Could not read the fixture port") }
        return Int(UInt16(bigEndian: address.sin_port))
    }
}
