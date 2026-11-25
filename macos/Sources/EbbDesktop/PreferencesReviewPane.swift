import EbbCore
import SwiftUI

struct PreferenceChange: Identifiable {
    let id: String
    let title: String
    let saved: String
    let draft: String

    static func between(_ saved: EbbCore.Settings, _ draft: EbbCore.Settings) -> [Self] {
        var changes = [
            Self(id: "root", title: "Default scan location", saved: saved.root.isEmpty ? "This Mac" : saved.root, draft: draft.root.isEmpty ? "This Mac" : draft.root),
            Self(id: "workers", title: "Parallel scan workers", saved: saved.threads == 0 ? "Automatic" : saved.threads.formatted(), draft: draft.threads == 0 ? "Automatic" : draft.threads.formatted()),
            Self(id: "old", title: "Old files", saved: "\(saved.staleDays) days", draft: "\(draft.staleDays) days"),
            Self(id: "large", title: "Large files", saved: saved.largeFile, draft: draft.largeFile),
            Self(id: "background", title: "Keep scans fresh", saved: saved.backgroundScans ? "On" : "Off", draft: draft.backgroundScans ? "On" : "Off"),
            Self(id: "reminder", title: "Low-space reminder", saved: space(saved.lowSpaceGb), draft: space(draft.lowSpaceGb)),
        ].filter { $0.saved != $0.draft }
        let savedRules = Set(saved.protect)
        let draftRules = Set(draft.protect)
        if savedRules == draftRules, saved.protect != draft.protect {
            changes.append(Self(id: "rule-list", title: "Protection list", saved: "\(saved.protect.count) saved rules", draft: "Updated list · same paths"))
        }
        for rule in savedRules.subtracting(draftRules).sorted() {
            changes.append(Self(id: "removed-" + rule, title: rule, saved: "Protected by this rule", draft: "Rule removed"))
        }
        for rule in draftRules.subtracting(savedRules).sorted() {
            changes.append(Self(id: "added-" + rule, title: rule, saved: "Rule absent", draft: "Add protection rule"))
        }
        return changes
    }

    private static func space(_ value: Double) -> String { value == 0 ? "Off" : "\(value.formatted()) GB" }
}

struct PreferencesReviewPane: View {
    @ObservedObject var state: PreferencesState
    var focusOnOpen = false
    let close: () -> Void
    @FocusState private var backFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button(action: close) { Label("Back to settings", systemImage: "chevron.left") }
                    .keyboardShortcut(.cancelAction)
                    .focused($backFocused)
                Text("Review changes").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if state.newerSettings != nil {
                    Button("Update draft") { state.updateDraftFromSaved() }
                        .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(state.saving)
                }
            }.padding(.horizontal, 16).frame(height: 52)
            WorkspaceDivider()
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if state.newerSettings != nil {
                        note("Saved preferences have changed. Update the draft to bring in the latest values and keep your edits.", symbol: "arrow.triangle.2.circlepath")
                    } else if let error = state.saveError {
                        note(error, symbol: "exclamationmark.circle")
                    }
                    headings
                    if let baseline = state.baseline, let draft = state.draft {
                        ForEach(PreferenceChange.between(baseline, draft)) { change in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(change.title).font(.system(size: 14, weight: .semibold))
                                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                HStack(alignment: .top, spacing: 16) {
                                    value(change.saved, label: "Saved", ink: EbbTheme.secondary)
                                    value(change.draft, label: "Draft", ink: EbbTheme.ink)
                                }
                            }.padding(.vertical, 14)
                            WorkspaceDivider()
                        }
                    }
                }.padding(.horizontal, 16).padding(.bottom, 18)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(EbbTheme.panel).onAppear { if focusOnOpen { backFocused = true } }
    }

    private var headings: some View {
        HStack(spacing: 16) {
            Text(state.newerSettings == nil ? "Saved" : "Previously saved").frame(maxWidth: .infinity, alignment: .leading)
            Text("Draft").frame(maxWidth: .infinity, alignment: .leading)
        }.font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary).frame(height: 36)
            .accessibilityHidden(true).overlay(alignment: .bottom) { WorkspaceDivider() }
    }

    private func value(_ text: String, label: String, ink: Color) -> some View {
        Text(text).foregroundStyle(ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityLabel(label + " · " + text)
    }

    private func note(_ message: String, symbol: String) -> some View {
        Label(message, systemImage: symbol).font(EbbTheme.caption).foregroundStyle(EbbTheme.orange)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.vertical, 14)
    }
}
