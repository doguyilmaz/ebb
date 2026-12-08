import CEbbProcess

/// The pointed-to C atomic is the only state shared by the worker and cancellation callback.
final class OwnedProcessCancellation: @unchecked Sendable {
    let pointer: OpaquePointer
    init() throws {
        guard let pointer = ebb_process_cancel_create() else { throw BrewError.processUnavailable }
        self.pointer = pointer
    }
    func request() { ebb_process_cancel_request(pointer) }
    deinit { ebb_process_cancel_destroy(pointer) }
}
