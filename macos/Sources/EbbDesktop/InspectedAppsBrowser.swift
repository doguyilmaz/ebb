import SwiftUI

struct InspectedAppsBrowser: View {
    @ObservedObject var inspection: AppInspectionState
    let listing: InstalledAppsListing
    let running: Set<String>
    @Binding var selection: String?
    let context: UUID?
    let isLive: Bool
    let layout: AppLibraryLayout
    let position: AppLibraryReadingPosition

    var body: some View {
        switch layout {
        case .list: InstalledAppsList(listing: listing, running: running, selection: $selection, context: context, captions: captions, position: position)
        case .icons: InstalledAppsGrid(listing: listing, running: running, selection: $selection, context: context, captions: captions, position: position)
        }
    }

    private var captions: [String: String] {
        guard isLive, inspection.presenceSelection == nil, let path = inspection.phase.path else { return [:] }
        let status: String
        switch inspection.phase {
        case .idle: return [:]
        case .checking, .refreshing: status = "Checking files…"
        case .cancelling: status = "Stopping check…"
        case .stopped(_, _, let confirmation): status = confirmation.title(hasEarlierCheck: false)
        case .ready(let ready): status = ready.report.complete ? "Ready to review" : "Partial check"
        case .expired: status = "Check again"
        case .failed, .refreshFailed: status = "Check unavailable"
        case .catalogueChanged: status = "Refresh library"
        }
        if listing.installationHint(for: path) != nil { return [path: status] }
        let parent = URL(fileURLWithPath: path, isDirectory: true).deletingLastPathComponent().lastPathComponent
        return [path: status + " · " + parent]
    }
}
