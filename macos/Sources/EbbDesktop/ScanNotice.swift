enum ScanNotice {
    case operationBusy

    var title: String { "Another task is running" }
    var summary: String { "Another task is running · try again shortly" }
    var detail: String {
        "ebb is finishing another disk operation. Your previous results are still available. Try Scan again when it finishes."
    }
}
