import Darwin

enum CloudFileReadPolicy {
    /// The operation stays synchronous so the policy and the read use the same thread.
    static func keepingFilesLocal<T>(_ operation: () throws -> T) throws -> T {
        let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
        let scope = IOPOL_SCOPE_THREAD
        let previous = getiopolicy_np(type, scope)
        guard previous >= 0 else { throw DuplicatePreviewError.unavailable }
        if previous == IOPOL_MATERIALIZE_DATALESS_FILES_OFF { return try operation() }
        guard setiopolicy_np(type, scope, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) == 0 else {
            throw DuplicatePreviewError.unavailable
        }
        let read = Result {
            guard getiopolicy_np(type, scope) == IOPOL_MATERIALIZE_DATALESS_FILES_OFF else {
                throw DuplicatePreviewError.unavailable
            }
            return try operation()
        }
        guard setiopolicy_np(type, scope, previous) == 0 else { throw DuplicatePreviewError.unavailable }
        return try read.get()
    }
}
