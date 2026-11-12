import AppKit
import EbbCore
import SwiftUI

struct PreferencesView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: PreferencesState
    @AppStorage("appearance") private var appearance = "system"

    init(store: EbbStore) { self.store = store; state = store.preferencesState }

    var body: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 22) {
                EbbPageHeading(title: "Settings", subtitle: "Where to look, what to keep, and when to let you know.")
                EbbLabel(text: "Scanning").padding(.top, 8)
                VStack(spacing: 0) {
                    EbbSettingRow(title: "Default location", detail: "Leave empty to scan this Mac.") { HStack {
                            input("A folder path", text: $state.root)
                            Button("Browse…") { Task { if let path = await chooseFolder() { state.root = path } } }
                        } }
                    EbbSettingRow(title: "Scanner workers", detail: "0 chooses automatically. Maximum 64.") {
                        Stepper(value: $state.threads, in: 0...64) {
                            Text(state.threads == 0 ? "Automatic" : "\(state.threads) workers").font(EbbTheme.mono(11))
                        }.frame(maxWidth: 220)
                    }
                    EbbSettingRow(title: "Stale after", detail: "When an untouched item becomes old.") {
                        HStack {
                            TextField("90", value: $state.staleDays, format: .number).frame(width: 70)
                            Text("days").foregroundStyle(EbbTheme.muted)
                        }
                    }
                    EbbSettingRow(title: "Large files", detail: "Highlight files above this size.") { input("1GB", text: $state.largeFile) }
                }.textFieldStyle(.plain)
                Rectangle().fill(EbbTheme.line).frame(height: 1)
                EbbLabel(text: "Protected paths")
                VStack(alignment: .leading, spacing: 10) {
                    Text("Protected paths").font(EbbTheme.strong(13))
                    Text("One path or glob per line. These places stay out of cleanup plans.")
                        .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
                    TextEditor(text: $state.protect).font(EbbTheme.mono(11)).frame(height: 90).padding(10)
                        .background(EbbTheme.panel).overlay(Rectangle().stroke(EbbTheme.line, lineWidth: 1))
                        .accessibilityLabel("Protected paths")
                }
                HStack {
                    Button("Protect a folder…") { Task { if let path = await chooseFolder() { state.protect += (state.protect.isEmpty ? "" : "\n") + path + "/**" } } }
                    Menu("Suggestions") {
                        ForEach(["Documents", "Desktop", "Pictures", "Movies", "Music"], id: \.self) { name in
                            Button(name) { state.protect += (state.protect.isEmpty ? "" : "\n") + "~/" + name + "/**" }
                        }
                    }.fixedSize()
                }
                Rectangle().fill(EbbTheme.line).frame(height: 1)
                EbbLabel(text: "Background service")
                VStack(spacing: 0) {
                    EbbSettingRow(title: "Keep scans fresh", detail: "While the background service runs.") {
                        Toggle("Keep scans fresh", isOn: $state.background).labelsHidden().toggleStyle(.switch).tint(EbbTheme.green)
                    }
                    EbbSettingRow(title: "Low-space reminder", detail: "Set to 0 to turn reminders off.") {
                        HStack {
                            TextField("20", value: $state.lowSpace, format: .number).frame(width: 70)
                            Text("GB available").foregroundStyle(EbbTheme.muted)
                        }
                    }
                }.textFieldStyle(.plain)
                HStack {
                    Button("Full Disk Access ↗") { store.openPrivacySettings() }.buttonStyle(EbbButtonStyle(tone: .quiet))
                    Spacer()
                    if state.dirty { Text("Unsaved changes").font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted) }
                    else if state.saved { EbbBadge(text: "Saved") }
                    Button(state.saving ? "Saving…" : "Save preferences") { Task { await save() } }
                        .buttonStyle(EbbButtonStyle(tone: .primary))
                }
                ServiceSettingsView(store: store)
                EbbLabel(text: "Appearance")
                HStack {
                    ForEach(["system", "light", "dark"], id: \.self) { value in
                        Button(value.capitalized) { appearance = value }
                            .buttonStyle(EbbButtonStyle(tone: appearance == value ? .primary : .secondary))
                    }
                }
                if let status = store.status {
                    EbbLabel(text: "Engine \(status.version) · \(status.sandboxed ? "sample workspace" : "this Mac")")
                }
            }.padding(22).disabled(state.saving || store.settings == nil)
        }.font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(EbbButtonStyle()).onAppear { read() }.onChange(of: store.settings) { _ in read() }
    }

    private func input(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text).textFieldStyle(.plain).font(EbbTheme.mono(11))
            .padding(10).background(EbbTheme.panel)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(EbbTheme.line, lineWidth: 1))
    }

    private func read() {
        if let settings = store.settings { state.accept(settings) }
    }

    private func chooseFolder() async -> String? {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.prompt = "Choose folder"
        return await picker.begin() == .OK ? picker.url?.path : nil
    }

    private func save() async {
        state.saving = true
        state.saved = false
        if await store.saveSettings(state.draft), let settings = store.settings {
            state.accept(settings, force: true)
            state.saved = true
        }
        state.saving = false
    }
}
