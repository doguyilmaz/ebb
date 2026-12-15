import EbbCore
import EbbRuntime
import SwiftUI

struct FindingDetailView: View {
    @ObservedObject var store: EbbStore
    let finding: FindingView
    let context: FindingDetailContext
    let showLocations: (() -> Void)?
    let showProtectedLocations: (() -> Void)?
    let showReviewLocations: (() -> Void)?
    let changeIgnore: (() async -> Void)?
    let sourceUnavailable: Bool
    @State private var ignoring = false
    @State private var modelStore: ModelStore?
    @State private var showsNote = false

    init(store: EbbStore, finding: FindingView, context: FindingDetailContext = .inline, showLocations: (() -> Void)? = nil,
         showProtectedLocations: (() -> Void)? = nil, showReviewLocations: (() -> Void)? = nil,
         changeIgnore: (() async -> Void)? = nil, sourceUnavailable: Bool = false) {
        self.store = store; self.finding = finding; self.context = context
        self.showLocations = showLocations
        self.showProtectedLocations = showProtectedLocations
        self.showReviewLocations = showReviewLocations
        self.changeIgnore = changeIgnore
        self.sourceUnavailable = sourceUnavailable
    }

    private var revealLocation: ((String) -> Void)? {
        guard !sourceUnavailable else { return nil }
        return store.revealSavedPath
    }

    private var hasExplanation: Bool { !finding.why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if context == .details {
                fullDetails
            } else {
                if context == .inspector {
                    VStack(alignment: .leading, spacing: 12) {
                        FindingImpactSummary(finding: finding, showProtectedLocations: showProtectedLocations, showReviewLocations: showReviewLocations)
                        if hasExplanation {
                            WorkspaceDivider()
                            explanation(expanded: false)
                        }
                    }.padding(16)
                        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(EbbTheme.line, lineWidth: 0.5).allowsHitTesting(false) }
                } else {
                    FindingImpactSummary(finding: finding)
                    if hasExplanation { explanation(expanded: false) }
                }
                if ["models.local", "huggingface.cache"].contains(finding.ruleId), !sourceUnavailable, store.canUseSavedLocation {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(ModelStore.allCases.filter { source in
                            finding.targets.contains { FilePathKey.matches($0.path, source.location) }
                        }) { source in
                            Button("Compare \(source.name) models…") { modelStore = source }.buttonStyle(EbbButtonStyle())
                        }
                    }.sheet(item: $modelStore) { source in LocalModelsView(source: source) }
                }
                if finding.canReview, finding.alloc > finding.bytes {
                    Label("\(DiskFormat.bytes(finding.alloc - finding.bytes)) shared with other copies stays on disk", systemImage: "square.on.square")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if context == .inspector, !finding.targets.isEmpty, let showLocations {
                    FindingLocationsPreview(targets: finding.targets, reveal: revealLocation, showAll: showLocations)
                }
            }
            if context == .inline {
                DisclosureGroup("Full details") { fullDetails.padding(.top, 10) }
                if !finding.targets.isEmpty {
                    DisclosureGroup("\(finding.targets.count.formatted()) recorded \(finding.targets.count == 1 ? "location" : "locations")") {
                        FindingLocationsView(targets: finding.targets, findingID: finding.id, protectedCount: finding.keptLocations,
                            reviewCount: finding.partiallyProtectedReviewCount, reveal: revealLocation)
                            .frame(height: 280).padding(.top, 10)
                    }
                }
            }
            if context != .inspector, store.status?.askAvailable == true {
                DisclosureGroup("Ask about this") { AskView(client: store.client, target: ["findingId": finding.id]).padding(.top, 12) }
            }
            if context == .inline {
                if showsNote || !(finding.userNote ?? "").isEmpty { NoteEditor(client: store.client, key: "finding:\(finding.id)", initial: finding.userNote ?? "") }
                HStack(spacing: 18) {
                    Button(ignoring ? "Updating…" : finding.ignored ? "Stop ignoring" : "Ignore this item") {
                        guard !ignoring, let changeIgnore else { return }
                        ignoring = true
                        Task {
                            await changeIgnore()
                            ignoring = false
                        }
                    }.disabled(ignoring || changeIgnore == nil || store.working)
                    if !showsNote && (finding.userNote ?? "").isEmpty { Button("Add a note…") { showsNote = true } }
                }.buttonStyle(.borderless).foregroundStyle(EbbTheme.muted)
            }
        }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func explanation(expanded: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Why it’s here").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            Text(finding.why).foregroundStyle(EbbTheme.secondary)
                .lineLimit(expanded ? nil : 2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var fullDetails: some View {
        VStack(alignment: .leading, spacing: 20) {
            if hasExplanation { explanation(expanded: true) }
            FindingImpactSummary(finding: finding, expanded: true, showProtectedLocations: showProtectedLocations,
                                 showReviewLocations: showReviewLocations)
            if !finding.evidence.isEmpty || !(finding.notes ?? "").isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Evidence & context").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    if let notes = finding.notes, !notes.isEmpty { Text(notes).fixedSize(horizontal: false, vertical: true) }
                    ForEach(Array(finding.evidence.enumerated()), id: \.offset) { _, evidence in
                        Text(evidence).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.textSelection(.enabled)
    }
}
