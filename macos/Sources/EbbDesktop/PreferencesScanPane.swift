import SwiftUI

struct PreferencesScanPane: View {
    @ObservedObject var state: PreferencesState
    let chooseFolder: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            PreferenceSection(title: "Default location", symbol: "folder") {
                HStack(spacing: 12) {
                    PreferenceTextField("This Mac", text: $state.root, label: "Default scan location")
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                    Button("Choose folder…", action: chooseFolder)
                    Button("Use this Mac") { state.root = "" }.buttonStyle(.borderless).disabled(state.root.isEmpty)
                }
                Text("New scans start here. The toolbar lets you scan a different folder anytime.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 16) {
                PreferenceSection(title: "What stands out", symbol: "sparkle.magnifyingglass", fillHeight: true) {
                    VStack(spacing: 8) {
                        EbbSettingRow(title: "Old files", detail: "Highlight files untouched this long.", issue: state.staleDaysIssue) {
                            HStack(spacing: 6) {
                                PreferenceTextField("90", text: $state.staleDays, label: "Old files after days",
                                    hint: state.staleDaysIssue ?? "Enter a whole number from 1 to 3650.", style: .shortNumber)
                                    .frame(width: 58, height: 28)
                                Text("days").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            }
                        }
                        Divider()
                        EbbSettingRow(title: "Large files", detail: "Highlight files above this size.") {
                            PreferenceTextField("1GiB", text: $state.largeFile, label: "Large file threshold")
                                .frame(width: 90, height: 28)
                        }
                    }
                }
                PreferenceSection(title: "Scan behavior", symbol: "speedometer", fillHeight: true) {
                    VStack(spacing: 8) {
                        EbbSettingRow(title: "Parallel workers", detail: "Automatic chooses a worker count for your Mac.", issue: state.workersIssue) {
                            Stepper(value: $state.threads, in: 0...64) {
                                Text(state.threads == 0 ? "Automatic" : "\(state.threads)")
                                    .font(EbbTheme.caption.monospacedDigit()).frame(minWidth: 66, alignment: .trailing)
                            }.accessibilityLabel("Parallel scan workers")
                                .accessibilityValue(state.threads == 0 ? "Automatic" : "\(state.threads)")
                                .help("Set the number of folders ebb reads at once. Choose Automatic or 1–64 workers.")
                        }
                        Divider()
                        EbbSettingRow(title: "Keep scans fresh", detail: "Check for changes while the background service runs.") {
                            Toggle("Keep scans fresh", isOn: $state.background).labelsHidden()
                                .toggleStyle(.switch).tint(EbbTheme.tide).controlSize(.regular)
                        }
                    }
                }
            }.fixedSize(horizontal: false, vertical: true)
        }
    }
}
