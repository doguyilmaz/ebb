enum DuplicateMode: CaseIterable {
    case exact, images, pdfs

    var title: String {
        switch self {
        case .exact: "Exact copies"
        case .images: "Similar images"
        case .pdfs: "Similar PDFs"
        }
    }

    var detail: String {
        switch self {
        case .exact: "Identical content. Choose the copy to keep, then remove the rest."
        case .images: "Start with a photo. Explore the images that look closest to it."
        case .pdfs: "Compare the pages of local PDFs side by side."
        }
    }
}
