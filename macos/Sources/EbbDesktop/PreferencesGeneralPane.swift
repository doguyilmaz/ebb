import SwiftUI

struct PreferencesGeneralPane: View {
    @ObservedObject var state: PreferencesState
    @Binding var appearance: String
    @Binding var showMenuBar: Bool
    let engineEditable: Bool
    let showConnections: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            PreferenceSection(title: "Appearance", symbol: "circle.lefthalf.filled", fillHeight: true, scope: "Applies immediately") {
                HStack(spacing: 6) {
                    PreferenceAppearanceOption(value: "system", title: "System", selection: $appearance)
                    PreferenceAppearanceOption(value: "light", title: "Light", selection: $appearance)
                    PreferenceAppearanceOption(value: "dark", title: "Dark", selection: $appearance)
                }.frame(height: 116, alignment: .top)
                Divider()
                EbbSettingRow(title: "Menu bar access", detail: "Open ebb from the menu bar while it’s running.") {
                    Toggle("Show ebb in the menu bar", isOn: $showMenuBar).labelsHidden()
                        .toggleStyle(.switch).tint(EbbTheme.tide).controlSize(.regular)
                }
            }
            PreferenceSection(title: "Space reminders", symbol: "externaldrive.badge.exclamationmark", fillHeight: true, scope: "Save to apply") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Remind me when free space drops below").font(EbbTheme.body.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        PreferenceTextField(engineEditable ? "20" : "", text: $state.lowSpace, label: "Low-space reminder in GB",
                            hint: state.lowSpaceIssue ?? "Enter a whole number from 0 to 100000. Zero turns reminders off.",
                            style: .largeNumber)
                            .fixedSize()
                        Text("GB available").foregroundStyle(EbbTheme.secondary)
                    }.disabled(!engineEditable)
                    PreferenceFieldHint(hint: "Use 0 to turn reminders off.", issue: state.lowSpaceIssue)
                }.frame(height: 116, alignment: .topLeading)
                Divider()
                EbbSettingRow(title: "Background service", detail: "Check free space while ebb is closed.") {
                    Button(action: showConnections) {
                        HStack(spacing: 6) {
                            Text("Connections")
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        }
                    }.buttonStyle(.borderless).font(EbbTheme.body).foregroundStyle(EbbTheme.tide)
                        .accessibilityLabel("Background service settings")
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}
