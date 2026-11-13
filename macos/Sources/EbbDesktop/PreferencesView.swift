import AppKit
import EbbCore
import SwiftUI

struct PreferencesView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: PreferencesState
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("showMenuBar") private var showMenuBar = true

    init(store: EbbStore) { self.store = store; state = store.preferencesState }

    var body: some View {
        VStack(spacing: 0) {
            EbbPageHeading(title: "Settings", subtitle: "Make ebb work the way you do.")
                .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    EbbSettingRow(title: "Appearance", detail: "Follow your Mac or choose a look.") {
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
                    }
                    EbbSettingRow(title: "Menu bar", detail: "Quick access while ebb is open.") {
                        Toggle("Show ebb in the menu bar", isOn: $showMenuBar).labelsHidden().toggleStyle(.switch).tint(EbbTheme.tide)
                    }
                    Divider()
                    VStack(spacing: 4) {
                        EbbSettingRow(title: "Scan location", detail: "Leave empty to scan this Mac.") {
                            HStack {
                                TextField("This Mac", text: $state.root).textFieldStyle(.roundedBorder)
                                Button("Choose…") { Task { if let path = await chooseFolder() { state.root = path } } }
                            }
                        }
                        EbbSettingRow(title: "Old files", detail: "Highlight files untouched for this long.") {
                            HStack(spacing: 9) {
                                TextField("90", value: $state.staleDays, format: .number).textFieldStyle(.roundedBorder).frame(width: 70)
                                Text("days").foregroundStyle(EbbTheme.muted)
                            }
                        }
                        EbbSettingRow(title: "Low-space reminder", detail: "Remind me below this much free space. Use 0 to turn it off.") {
                            HStack(spacing: 9) {
                                TextField("20", value: $state.lowSpace, format: .number).textFieldStyle(.roundedBorder).frame(width: 70)
                                Text("GB available").foregroundStyle(EbbTheme.muted)
                            }
                        }
                    }
                    Divider()
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("These folders stay out of cleanup plans. Add a folder below, or enter one path or pattern per line.")
                                .foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
                            TextEditor(text: $state.protect).font(.system(size: 13, design: .monospaced)).frame(height: 110)
                                .modifier(EbbListSurface()).padding(8).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(EbbTheme.line))
                                .accessibilityLabel("Folders excluded from cleanup")
                            HStack {
                                Button("Add a folder…") { Task { if let path = await chooseFolder() { state.protect += (state.protect.isEmpty ? "" : "\n") + path + "/**" } } }
                                Menu("Suggestions") {
                                    ForEach(["Documents", "Desktop", "Pictures", "Movies", "Music"], id: \.self) { name in
                                        Button(name) { state.protect += (state.protect.isEmpty ? "" : "\n") + "~/" + name + "/**" }
                                    }
                                }.fixedSize()
                            }
                        }.padding(.top, 14)
                    } label: { Text("Folders to keep").font(.system(size: 15, weight: .semibold)) }
                    Divider()
                    DisclosureGroup {
                        ServiceSettingsView(store: store).padding(.top, 14)
                    } label: { Text("Background, disks & web access").font(.system(size: 15, weight: .semibold)) }
                    Divider()
                    DisclosureGroup {
                        VStack(spacing: 4) {
                            EbbSettingRow(title: "Parallel workers", detail: "Automatic works for most disks. Maximum 64.") {
                                Stepper(value: $state.threads, in: 0...64) {
                                    Text(state.threads == 0 ? "Automatic" : "\(state.threads) workers").monospacedDigit()
                                }.frame(maxWidth: 220)
                            }
                            EbbSettingRow(title: "Large files", detail: "Highlight files above this size.") {
                                TextField("1GB", text: $state.largeFile).textFieldStyle(.roundedBorder).frame(width: 140)
                            }
                            EbbSettingRow(title: "Keep scans fresh", detail: "Check for changes while the background service is running.") {
                                Toggle("Keep scans fresh", isOn: $state.background).labelsHidden().toggleStyle(.switch).tint(EbbTheme.tide)
                            }
                        }.padding(.top, 8)
                    } label: { Text("Advanced scan options").font(.system(size: 15, weight: .semibold)) }
                    if let status = store.status {
                        Text("Engine \(status.version) · \(status.sandboxed ? "sample workspace" : "this Mac")")
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.muted).padding(.top, 4)
                    }
                }.frame(maxWidth: 900, alignment: .leading).padding(.horizontal, 28).padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                Button("Full Disk Access…") { store.openPrivacySettings() }.buttonStyle(.borderless)
                Spacer()
                if state.dirty { Text("Unsaved changes").foregroundStyle(EbbTheme.muted) }
                else if state.saved { Label("Saved", systemImage: "checkmark").foregroundStyle(EbbTheme.tide) }
                Button(state.saving ? "Saving…" : "Save preferences") { Task { await save() } }
                    .buttonStyle(.borderedProminent).tint(EbbTheme.tide).disabled(!state.dirty || state.saving)
            }.font(.system(size: 13)).padding(.horizontal, 24).frame(height: 64).background(EbbTheme.panel)
                .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
        }.font(.system(size: 13)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(.bordered).disabled(state.saving || store.settings == nil)
            .onAppear { read() }.onChange(of: store.settings) { _ in read() }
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
