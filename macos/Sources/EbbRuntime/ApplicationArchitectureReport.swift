import Foundation

public struct ApplicationArchitectureReport: Equatable, Sendable {
    public let executableBytes: UInt64
    public let architectures: [MachOArchitecture]
    public init(executableBytes: UInt64, architectures: [MachOArchitecture]) {
        self.executableBytes = executableBytes; self.architectures = architectures
    }
    public var isUniversal: Bool { architectures.count > 1 }
}
