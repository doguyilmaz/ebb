import EbbRuntime

@MainActor
struct ImageSearchStatus {
    let title: String
    let detail: String
    init(_ phase: ImageSearchPhase, isPDF: Bool = false) {
        let items = isPDF ? "PDFs" : "images"
        switch phase {
        case .idle:
            title = isPDF ? "Choose a folder, then a PDF to compare." : "Choose a folder, then an image to compare."
            detail = isPDF ? "Compare up to 12 pages per PDF, with a 32 MiB file limit. Pages are compared in order." :
                "Still images are compared locally. No files are moved or removed."
        case .discovering(_, let state, _): title = "Finding \(items) · \((state?.discovery?.files ?? 0).formatted()) files seen"; detail = "Building a fresh inventory in the selected folder."
        case .comparing(let progress, _):
            switch progress {
            case .loading(let done, let total): title = "Preparing \(items) · \(done.formatted()) of \(total.formatted())"
            case .comparing(let done, let total): title = "Comparing \(items) · \(done.formatted()) of \(total.formatted())"
            case .validating(let done, let total): title = "Checking files · \(done.formatted()) of \(total.formatted())"
            }
            detail = "Your previous result stays visible until the new comparison is ready."
        case .cancelling: title = "Stopping search…"; detail = "Waiting for active reads to finish."
        case .ready(let result):
            title = "\(result.comparison.ranked.count.formatted()) \(items) compared · closest first"
            let explanation = isPDF ? "The page with the largest visual change determines the order. Text and PDF metadata are outside this comparison." :
                "Resemblance does not establish identical content."
            detail = "Compared " + result.completedAt.formatted(date: .abbreviated, time: .shortened) + ". " + explanation
        case .expired: title = "Earlier comparison · search again to refresh"; detail = "This inventory expired. Existing results remain visible; new previews need a fresh search."
        case .stopped(let result): title = result == nil ? "Search stopped" : "Search stopped · earlier comparison kept"; detail = "No files were moved or removed."
        case .disconnected(let result, let folder):
            title = result == nil ? "Search disk disconnected" : "Search disk disconnected · earlier comparison kept"
            detail = "Reconnect the disk for \(DiskFormat.locationName(folder)), then choose the search folder again."
        case .failed(_, let message): title = isPDF ? "PDF search needs attention" : "Image search needs attention"; detail = message
        }
    }
}
