import EbbCore
import SwiftUI

struct DuplicateReviewToggle: View {
    @ObservedObject var choices: DuplicateChoices
    let group: DuplicateGroup?
    let enabled: Bool
    var compact = false

    var body: some View {
        let revision = choices.resultRevision
        let needsSearch = group.map { choices.previewChangedMatches.contains($0.id) } == true
        Group {
            if needsSearch {
                Label(compact ? "Search again" : "Search again to review", systemImage: "exclamationmark.circle")
                    .foregroundStyle(EbbTheme.warning)
                    .accessibilityLabel("Search again to review")
                    .help("A copy no longer matches this search. Run the search again.")
            } else {
                Toggle(compact ? "Include match" : "Include match in review", isOn: Binding(
                    get: { group.map { !choices.skippedGroups.contains($0.id) } ?? false },
                    set: { value in
                        if let group, enabled { choices.include(value, group: group, revision: revision) }
                    }
                ))
                .toggleStyle(.checkbox)
                .accessibilityLabel("Include match in review")
                .disabled(!enabled || group == nil)
                .help(group.map { choices.changedMatches.contains($0.id) } == true
                      ? "This match changed since the last search. Check its copies before including it again."
                      : "Clear this checkbox to leave every copy of this match in place.")
                .accessibilityIdentifier("duplicates.include-match")
            }
        }
        .font(EbbTheme.caption)
        .fixedSize()
    }
}
