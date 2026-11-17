import EbbRuntime

struct ImageSearchStatus {
    let title: String
    let detail: String
    init(_ phase: ImageSearchPhase) {
        switch phase {
        case .idle: title = "Choose a folder, then an image to compare."; detail = "Still images are compared locally. No files are moved or removed."
        case .discovering(_, let state, _): title = "Finding images · \((state?.discovery?.files ?? 0).formatted()) files seen"; detail = "Building a fresh image inventory in the selected folder."
        case .comparing(let progress, _):
            switch progress {
            case .loading(let done, let total): title = "Preparing images · \(done.formatted()) of \(total.formatted())"
            case .comparing(let done, let total): title = "Comparing images · \(done.formatted()) of \(total.formatted())"
            case .validating(let done, let total): title = "Checking files · \(done.formatted()) of \(total.formatted())"
            }
            detail = "Your previous result stays visible until the new comparison is ready."
        case .cancelling: title = "Stopping image search…"; detail = "Waiting for active reads to finish."
        case .ready(let result): title = "\(result.comparison.ranked.count.formatted()) images ordered · closest first"; detail = "Compared " + result.completedAt.formatted(date: .abbreviated, time: .shortened) + ". Resemblance does not establish identical content."
        case .expired: title = "Earlier comparison · search again to refresh"; detail = "This inventory expired. Existing results remain visible; new previews need a fresh search."
        case .stopped(let result): title = result == nil ? "Search stopped" : "Search stopped · earlier comparison kept"; detail = "No files were moved or removed."
        case .failed(_, let message): title = "Image search needs attention"; detail = message
        }
    }
}
