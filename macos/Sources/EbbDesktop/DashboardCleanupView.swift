import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    let reading: StorageDashboardReading
    let locationUnavailable: Bool
    let locationRemounted: Bool
    private func explanation(count: Int, hasSuggestions: Bool) -> String {
        if hasSuggestions {
            if locationUnavailable { return "\(count.formatted()) saved \(count == 1 ? "suggestion" : "suggestions")" }
            return "\(count.formatted()) \(count == 1 ? "suggestion" : "suggestions")"
        }
        if locationRemounted { return "You can browse the saved scan now. Rescan this location to review its current files." }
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
        let files = store.selectedPaths
        let findings = store.selectedFindings
        let selected = files.count + findings.count
        let selectionScope = [
            files.isEmpty ? nil : "\(files.count.formatted()) from Browse",
            findings.isEmpty ? nil : "\(findings.count.formatted()) \(findings.count == 1 ? "suggestion" : "suggestions")"
        ].compactMap { $0 }.joined(separator: " · ")
        let hasDraft = selected > 0
        let draftReady = findings.isEmpty || store.canReviewCleanupFindings
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Cleanup suggestions").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                if !hasDraft && !locationUnavailable {
                    Spacer(minLength: 0)
                    Button {
                        Task {
                            guard isCurrent(), !store.working else { return }
                            await store.openLargeFiles(sortedBy: "size")
                        }
                    } label: {
                        Text("Large files")
                    }
                    .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                    .disabled(!isCurrent() || store.working)
                    .help("Browse the largest files in this scan, sorted by size")
                    .accessibilityIdentifier("storage.large-files")
                } else if hasDraft && hasSuggestions && (draftReady || locationUnavailable) {
                    Spacer(minLength: 0)
                    Button("All suggestions") {
                        guard isCurrent(), store.overviewPhase(.findings) == .ready, !store.working else { return }
                        store.showCleanup()
                    }.font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                        .disabled(!isCurrent() || store.working)
                        .accessibilityValue("\(count.formatted()) \(count == 1 ? "suggestion" : "suggestions")")
                }
            }
            Group {
                if hasSuggestions {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(DiskFormat.bytes(reading.reclaimable)).font(EbbTheme.display).monospacedDigit()
                        Text("estimated").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                } else if hasDraft {
                    Text("\(selected.formatted()) \(selected == 1 ? "item" : "items") selected")
                        .font(EbbTheme.title).monospacedDigit().lineLimit(1)
                } else {
                    Text(phase == .pending ? "Checking suggestions" : phase.error != nil ? "Suggestions unavailable" : "No suggestions")
                        .font(EbbTheme.title).lineLimit(1)
                }
            }
            .frame(height: 36, alignment: .leading).accessibilityElement(children: .combine)
            Text(hasDraft ? draftExplanation(scope: hasSuggestions ? "Selected: " + selectionScope : selectionScope, ready: draftReady, phase: phase) :
                explanation(count: count, hasSuggestions: hasSuggestions))
                .lineLimit(2).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button {
                    Task {
                        guard !Task.isCancelled, isCurrent(), !store.working else { return }
                        if locationUnavailable { await store.showSavedFolderMap(snapshot.root) }
                        else { await store.showFolderContents(snapshot.root) }
                    }
                } label: {
                    Text(locationUnavailable ? "Browse saved map" : "Browse files")
                }.buttonStyle(EbbButtonStyle(tone: hasDraft || hasSuggestions ? .secondary : .primary)).fixedSize()
                Spacer(minLength: 0)
                if hasDraft {
                    Button(locationRemounted ? "Rescan location" : locationUnavailable ? "Choose location…" : store.resumableSelectionReview != nil ? "Resume review…" : "Review selected…") {
                        guard isCurrent(), !store.working else { return }
                        if locationRemounted {
                            Task { await store.rescanRemountedLocation() }
                        } else if locationUnavailable {
                            store.showStoragePicker = true
                        } else if store.selectedPaths == files, store.selectedFindings == findings,
                                  let draft = WorkspaceSelectionReview(store: store, section: .overview) {
                            Task { await draft.open(in: store) }
                        }
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
                        .disabled(store.client == nil || store.reviewPlan != nil || (!locationUnavailable && !draftReady))
                        .accessibilityValue(selectionScope)
                        .accessibilityIdentifier("storage.review-selection")
                } else if hasSuggestions {
                    Button(locationUnavailable ? "View suggestions" : "See suggestions") {
                        guard isCurrent(), store.overviewPhase(.findings) == .ready, !store.working else { return }
                        store.showCleanup()
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
                }
            }.font(.system(size: 14, weight: .semibold)).controlSize(.large).frame(height: 32)
                .disabled(!isCurrent() || store.working)
            Text("Files stay in place until you confirm.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity).frame(height: 184, alignment: .topLeading)
    }

    private func draftExplanation(scope: String, ready: Bool, phase: OverviewReadPhase) -> String {
        if locationRemounted { return "Rescan to review current files. Select the files again after scanning." }
        if locationUnavailable { return "Choose the location to review these items." }
        if !ready {
            return phase.error == nil ? "Checking selected suggestions…" : "Retry suggestions to review the selection."
        }
        return scope
    }
}
