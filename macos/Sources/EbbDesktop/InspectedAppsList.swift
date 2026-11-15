import SwiftUI

struct InspectedAppsList: View {
    @ObservedObject var inspection: AppInspectionState
    let listing: InstalledAppsListing
    let running: Set<String>
    @Binding var selection: String?
    let context: UUID?
    let isLive: Bool

    var body: some View {
        InstalledAppsList(listing: listing, running: running, selection: $selection, context: context, captions: captions)
    }

    private var captions: [String: String] {
        guard isLive, let path = inspection.phase.path else { return [:] }
        let status: String
        switch inspection.phase {
        case .idle: return [:]
        case .checking, .refreshing: status = "Checking files…"
        case .cancelling: status = "Stopping check…"
        case .ready(let ready): status = ready.report.complete ? "Ready to review" : "Partial check"
        case .expired: status = "Check again"
        case .failed: status = "Check unavailable"
        }
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
        return [path: status + " · " + parent]
    }
}
