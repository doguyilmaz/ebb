import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    let reading: StorageDashboardReading
    let locationUnavailable: Bool
    private func explanation(count: Int, hasSuggestions: Bool) -> String {
        if hasSuggestions {
            if locationUnavailable { return "\(count.formatted()) saved \(count == 1 ? "suggestion" : "suggestions")" }
            return "\(count.formatted()) \(count == 1 ? "suggestion" : "suggestions") to review"
        }
        if locationUnavailable {
            return "Explore the saved scan. Choose the location again to review live files."
        }
        return "You can review individual files from this scan."
    }

    var body: some View {
        let snapshot = reading.snapshot
        let source = SavedScanSource(client: store.client, scan: snapshot)
        let isCurrent = { store.section == .overview && source.owns(store) && reading.revision == store.resultsRevision }
        let phase = reading.findingsPhase
        let count = reading.suggestions
        let hasSuggestions = phase == .ready && count > 0
        VStack(alignment: .leading, spacing: 9) {
            Text("Cleanup review").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            Group {
                if hasSuggestions {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(DiskFormat.bytes(reading.reclaimable)).font(EbbTheme.display).monospacedDigit()
                        Text("estimated").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                } else {
                    Text(phase == .pending ? "Checking suggestions" : phase.error != nil ? "Suggestions unavailable" : "No suggestions")
                        .font(EbbTheme.title).lineLimit(1)
                }
            }
            .frame(height: 36, alignment: .leading).accessibilityElement(children: .combine)
            Text(explanation(count: count, hasSuggestions: hasSuggestions))
                .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button {
                    Task {
                        guard !Task.isCancelled, isCurrent(), !store.working else { return }
                        if locationUnavailable { await store.showSavedFolderMap(snapshot.root) }
                        else { await store.showFolderContents(snapshot.root) }
                    }
                } label: {
                    Label(locationUnavailable ? "Browse saved map" : "Browse files",
                          systemImage: locationUnavailable ? "chart.pie" : "list.bullet")
                }.buttonStyle(EbbButtonStyle()).fixedSize()
                Spacer(minLength: 0)
                if hasSuggestions {
                    Button(locationUnavailable ? "View suggestions" : "Review suggestions") {
                        guard isCurrent(), store.overviewPhase(.findings) == .ready, !store.working else { return }
                        store.showCleanup()
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
                }
            }.font(.system(size: 14, weight: .semibold)).controlSize(.large).frame(height: 32)
                .disabled(!isCurrent() || store.working)
            Text("Files stay in place until you confirm.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity).frame(height: 184, alignment: .topLeading)
    }
}
