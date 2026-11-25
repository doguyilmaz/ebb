import EbbCore
import SwiftUI

struct DuplicateReviewToggle: View {
    @ObservedObject var choices: DuplicateChoices
    let group: DuplicateGroup?
    let enabled: Bool

    var body: some View {
        let revision = choices.resultRevision
        Toggle("Include match in review", isOn: Binding(
            get: { group.map { !choices.skippedGroups.contains($0.id) } ?? false },
            set: { value in
                if let group, enabled { choices.include(value, group: group, revision: revision) }
            }
        ))
        .toggleStyle(.checkbox)
        .font(EbbTheme.caption)
        .fixedSize()
        .disabled(!enabled || group == nil)
        .help("Clear this checkbox to leave every copy of this match in place.")
        .accessibilityIdentifier("duplicates.include-match")
    }
}
