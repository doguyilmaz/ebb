import EbbCore

struct DuplicateSearchOutcome {
    let title: String
    let message: String
    init(result: DuplicateResult?, running: Bool, error: String? = nil, stopped: Bool = false, discoveryProblems: Int = 0) {
        if running {
            title = "Searching for duplicates…"; message = "Comparing file content in the chosen location."
        } else if let error, !error.isEmpty {
            title = "Search could not finish"
            message = result == nil ? "Check the search message and try again." : "The previous search is still shown. Check the search message before trying again."
        } else if stopped {
            title = "Search stopped"; message = "Start a new search when you’re ready."
        } else if let result {
            if discoveryProblems > 0 {
                title = "Some locations could not be checked"
                message = "No matches were confirmed in the readable files. Check the folder’s access and search again."
            } else if result.skipped > 0 {
                title = "Some files could not be checked"
                message = "No matches were confirmed. \(result.skipped.formatted()) \(result.skipped == 1 ? "file was" : "files were") unavailable; check the location and search again."
            } else {
                title = result.referencePath == nil ? "No duplicates found" : "No identical copies found"
                message = result.referencePath == nil ? "No identical files were found at this minimum size. Choose a smaller size to check more files." : "No checked file in this folder matched the selected file."
            }
        } else {
            title = "Find identical files"
            message = "Choose a folder, or use your disk scan. Images, PDFs and other files are matched by exact content."
        }
    }
}
