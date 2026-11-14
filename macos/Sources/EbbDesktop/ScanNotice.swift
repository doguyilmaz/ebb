enum ScanNotice {
    case operationBusy
    case serviceChanging

    var title: String { self == .serviceChanging ? "Updating background service" : "Another task is running" }
    var summary: String { self == .serviceChanging ? "Updating background service · try again shortly" : "Another task is running · try again shortly" }
    var detail: String {
        self == .serviceChanging ? "Your saved results stay available while ebb changes its background service. Try Scan again when it finishes." : "ebb is finishing another disk operation. Your previous results are still available. Try Scan again when it finishes."
    }
}
