import SwiftUI

struct PreferencesScanPane: View {
    @ObservedObject var state: PreferencesState
    let chooseFolder: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            PreferenceSection(title: "Start here", symbol: "folder") {
                HStack(spacing: 12) {
                    PreferenceTextField("This Mac", text: $state.root, label: "Default scan location")
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                    Button("Choose folder…", action: chooseFolder)
                    Button("Use this Mac") { state.root = "" }.buttonStyle(.borderless).disabled(state.root.isEmpty)
                }
                Text("Your default location for a scan. Leave empty to scan this Mac; you can choose another folder from the toolbar anytime.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 18) {
                PreferenceSection(title: "What stands out", symbol: "sparkle.magnifyingglass", tint: EbbTheme.violet, fillHeight: true) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Old files").font(.system(size: 14, weight: .medium))
                        HStack {
                            PreferenceTextField("90", text: $state.staleDays, label: "Old files after days",
                                                       hint: state.staleDaysIssue ?? "Enter a whole number from 1 to 3650.")
                                .frame(width: 90, height: 28)
                            Text("days without changes").foregroundStyle(EbbTheme.secondary)
                        }
                        PreferenceFieldHint(hint: "Highlight untouched files after this long.", issue: state.staleDaysIssue)
                    }.frame(height: 96, alignment: .topLeading)
                    Divider()
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Large files").font(.system(size: 14, weight: .medium))
                            Text("Highlight files above this size.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }
                        Spacer(minLength: 8)
                        PreferenceTextField("1GB", text: $state.largeFile, label: "Large file threshold")
                            .frame(width: 90, height: 28)
                    }.frame(minHeight: 74, alignment: .topLeading)
                }
                PreferenceSection(title: "Scan behavior", symbol: "speedometer", tint: EbbTheme.blue, fillHeight: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        Stepper(value: $state.threads, in: 0...64) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Parallel workers").font(.system(size: 14, weight: .medium))
                                Text(state.threads == 0 ? "Automatic" : "\(state.threads) workers").monospacedDigit().foregroundStyle(EbbTheme.secondary)
                            }
                        }.accessibilityLabel("Parallel scan workers")
                            .help("How many folders ebb reads at the same time during a scan. Automatic chooses a balanced count for your Mac.")
                        PreferenceFieldHint(hint: "Automatic suits most disks. Up to 64 workers.", issue: state.workersIssue)
                    }.frame(height: 96, alignment: .topLeading)
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Keep scans fresh", isOn: $state.background).toggleStyle(.switch).tint(EbbTheme.tide)
                        Text("Check for changes while the background service is running.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    }.frame(minHeight: 74, alignment: .topLeading)
                }
            }.fixedSize(horizontal: false, vertical: true)
        }
    }
}
