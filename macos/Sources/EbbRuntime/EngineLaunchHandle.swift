import Foundation

struct EngineLaunchHandle {
    let process: Process
    let stderrURL: URL
    let stderrHandle: FileHandle
    let signal: EngineLaunchSignal
    var terminationRequested = false
}
