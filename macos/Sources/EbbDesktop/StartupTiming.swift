import Darwin
import Foundation

@MainActor
enum StartupTiming {
    enum Milestone: String, Hashable {
        case entryPoint, appInitialized, openingAppeared, connectionStarted, engineConnected
        case statusDecoded, connectionReady, workspaceAppeared, folderMapAppeared
        case overviewReadsStarted, folderMapReceived, folderMapReady
    }

    private static let enabled = getenv("EBB_STARTUP_TIMING").map { String(cString: $0) == "1" } == true
    private static var recorded: Set<Milestone> = []

    static func mark(_ milestone: Milestone) {
        guard enabled, recorded.insert(milestone).inserted else { return }
        print("ebb-startup \(milestone.rawValue) \(ProcessInfo.processInfo.systemUptime)")
    }
}
