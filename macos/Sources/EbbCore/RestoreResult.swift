import Foundation

public struct RestoreResult: Codable, Sendable, Equatable {
    public let operation: Operation
    public let receiptSaved: Bool
    public let scanError: String?
    public init(operation: Operation, receiptSaved: Bool, scanError: String? = nil) {
        self.operation = operation; self.receiptSaved = receiptSaved; self.scanError = scanError
    }
    public var needsScan: Bool { !(scanError ?? "").isEmpty }
}
