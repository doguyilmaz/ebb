import Foundation

@MainActor
final class AppLibraryReadingPosition {
    private var saved: (context: UUID, selection: String?, path: String, offset: CGFloat)?

    func remember(context: UUID?, selection: String?, path: String, offset: CGFloat) {
        guard let context else { return }
        saved = (context, selection, path, offset)
    }

    func row(in listing: InstalledAppsListing, context: UUID?, selection: String?) -> (index: Int, offset: CGFloat)? {
        guard let saved, saved.context == context, FilePathKey.matches(saved.selection, selection),
              let index = listing.row(for: saved.path) else { return nil }
        return (index, saved.offset)
    }
}
