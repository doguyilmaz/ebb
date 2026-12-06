import EbbRuntime

struct VisualExactSearch: Identifiable {
    let resultID: String
    let mode: DuplicateMode
    let folder: String
    let reference: DuplicatePreviewRequest
    let candidate: DuplicatePreviewRequest?
    let exactRevision: Int
    let replacesResult: Bool

    var id: String { resultID }
}
