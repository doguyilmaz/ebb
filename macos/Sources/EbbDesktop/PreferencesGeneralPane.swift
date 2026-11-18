import SwiftUI

struct PreferencesGeneralPane: View {
    @ObservedObject var state: PreferencesState
    @Binding var appearance: String
    @Binding var showMenuBar: Bool
    let engineEditable: Bool
    let showConnections: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            PreferenceSection(title: "Make it yours", symbol: "paintpalette", fillHeight: true) {
                HStack(spacing: 6) {
                    PreferenceAppearanceOption(value: "system", title: "System", selection: $appearance)
                    PreferenceAppearanceOption(value: "light", title: "Light", selection: $appearance)
                    PreferenceAppearanceOption(value: "dark", title: "Dark", selection: $appearance)
                }.frame(height: 132, alignment: .top)
                Divider()
                Toggle(isOn: $showMenuBar) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Menu bar access").font(.system(size: 14, weight: .medium))
                        Text("Keep ebb close while the app is open.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                }.toggleStyle(.switch).tint(EbbTheme.tide).accessibilityLabel("Show ebb in the menu bar")
                    .frame(minHeight: 70, alignment: .topLeading)
            }
            PreferenceSection(title: "Space reminders", symbol: "externaldrive.badge.exclamationmark", tint: EbbTheme.orange, fillHeight: true) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Get a low-space reminder before your disk fills up.").foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        TextField("20", text: $state.lowSpace)
                            .textFieldStyle(.roundedBorder).controlSize(.large)
                            .font(.system(size: 22, weight: .medium)).frame(width: 92, height: 34)
                            .accessibilityLabel("Low-space reminder in GB")
                            .accessibilityHint(state.lowSpaceIssue ?? "Enter a whole number from 0 to 100000. Zero turns reminders off.")
                        Text("GB available").foregroundStyle(EbbTheme.secondary)
                    }.disabled(!engineEditable)
                    PreferenceFieldHint(hint: "Use 0 to turn reminders off.", issue: state.lowSpaceIssue)
                }.frame(height: 132, alignment: .topLeading)
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Button(action: showConnections) {
                        HStack(spacing: 6) {
                            Text("Background service settings")
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        }.foregroundStyle(EbbTheme.tide)
                    }.buttonStyle(.borderless).font(.system(size: 14))
                    Text("The background service checks free space while ebb is closed.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }.frame(minHeight: 70, alignment: .topLeading)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}
