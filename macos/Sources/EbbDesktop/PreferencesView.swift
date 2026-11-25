import AppKit
import EbbCore
import SwiftUI

struct PreferencesView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: PreferencesState
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("showMenuBar") private var showMenuBar = true
    @State private var page: PreferencesPage
    @State private var hasVisitedConnections: Bool
    @State private var reviewingChanges = false
    @FocusState private var reviewButtonFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let service: ServiceSettingsService

    init(store: EbbStore, initialPage: PreferencesPage = .general, service: ServiceSettingsService = .live) {
        self.store = store; state = store.preferencesState; self.service = service
        _page = State(initialValue: initialPage)
        _hasVisitedConnections = State(initialValue: initialPage == .connections)
    }
    private var engineEditable: Bool { store.settings != nil && !state.saving }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 20) {
                EbbPageHeading(title: "Settings", subtitle: page.subtitle)
                Spacer(minLength: 10)
                VStack(alignment: .trailing, spacing: 7) {
                    Button("Full Disk Access…") { store.openPrivacySettings() }.buttonStyle(.borderless)
                    if let status = store.status {
                        Text("Engine \(status.version)" + (status.sandboxed ? " · sample workspace" : ""))
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                    }
                }
            }.padding(.horizontal, 24).frame(height: 86)
            HStack(spacing: 12) {
                Picker("Settings category", selection: $page) {
                    ForEach(PreferencesPage.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer(minLength: 0)
                if page != .connections && store.settings == nil && (store.client == nil || (store.pages.loadedSections.contains(.settings) && !store.loading)) {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle").foregroundStyle(EbbTheme.secondary)
                        Text(store.client == nil ? "Connect to edit scan settings." : "Scan settings unavailable.")
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                        if store.client != nil {
                            Button("Reload") { Task { await store.loadSettings() } }.controlSize(.small)
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 28).padding(.horizontal, 24).padding(.bottom, 18)
            ZStack {
                if hasVisitedConnections {
                    WorkspaceScrollView {
                        ServiceSettingsView(store: store, service: service).padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 24)
                            .frame(maxWidth: 1200, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RetainedScrollVisibility(visible: page == .connections).frame(width: 0, height: 0))
                    }.opacity(page == .connections ? 1 : 0).allowsHitTesting(page == .connections)
                        .accessibilityHidden(page != .connections).disabled(page != .connections)
                }
                if page != .connections {
                    WorkspaceScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            switch page {
                            case .general:
                                PreferencesGeneralPane(state: state, appearance: $appearance, showMenuBar: $showMenuBar, engineEditable: engineEditable) { page = .connections }
                            case .scanning:
                                PreferencesScanPane(state: state) { Task { if let path = await chooseFolder() { state.root = path } } }.disabled(!engineEditable)
                            case .protection:
                                PreferencesProtectionPane(state: state) { Task { if let path = await chooseFolder() { state.addProtection(path + "/**") } } }.disabled(!engineEditable)
                            case .connections: EmptyView()
                            }
                        }.padding(.horizontal, 24).padding(.top, 6).padding(.bottom, page == .scanning ? 20 : 24)
                            .frame(maxWidth: 1200, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: page)
                .opacity(reviewingChanges ? 0 : 1)
                .disabled(reviewingChanges).accessibilityHidden(reviewingChanges)
                .overlay {
                    if reviewingChanges {
                        PreferencesReviewPane(state: state) { showReview(false) }
                            .transition(.opacity)
                    }
                }
            footer
        }.font(.system(size: 14)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).buttonStyle(.bordered).controlSize(.large)
            .onAppear { read() }.onChange(of: store.settings) { _ in read() }
            .onChange(of: page) {
                if $0 == .connections { hasVisitedConnections = true }
                if reviewingChanges { showReview(false) }
            }
            .onChange(of: state.dirty) { if !$0 { reviewingChanges = false } }
            .onExitCommand { if reviewingChanges { showReview(false) } }
            .task { if store.settings == nil { await store.loadSettings() } }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(state.saving ? "Saving scan preferences…" : state.validationSummary != nil ? "Check highlighted values" : state.newerSettings != nil ? "Saved preferences changed" : state.saveError != nil ? "Save needs attention" : state.dirty ? "Unsaved scan preferences" : state.saved ? "Preferences saved" : "Your preferences")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(state.saveError != nil || state.validationSummary != nil || state.newerSettings != nil ? EbbTheme.orange : EbbTheme.ink)
                    if state.saving { ProgressView().controlSize(.small) }
                }.frame(height: 18, alignment: .leading)
                Text(state.validationSummary ?? (state.newerSettings != nil ? "Review the draft with the latest saved values." : state.dirty ? "Save all edits together." : "Appearance and menu bar choices apply immediately."))
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: 30, alignment: .topLeading)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                if let invalidPage = state.firstInvalidPage {
                    Button("Show") { reviewingChanges = false; page = invalidPage }.buttonStyle(.borderless)
                        .accessibilityLabel("Show invalid preference")
                } else if state.dirty && !reviewingChanges {
                    Button("Review changes") { showReview(true) }.buttonStyle(.borderless)
                        .foregroundStyle(EbbTheme.tide).focused($reviewButtonFocused)
                }
            }.frame(width: 110, height: 28).fixedSize()
            Button("Discard changes") { state.discardChanges() }.fixedSize().disabled(!state.dirty || state.saving)
            Button("Save preferences") { Task { await state.save(using: store) } }
                .buttonStyle(.borderedProminent).tint(EbbTheme.tideFill).fixedSize()
                .disabled(!state.dirty || state.draft == nil || state.saving || state.newerSettings != nil || store.client == nil)
        }.padding(.horizontal, 24).frame(height: 76).background(EbbTheme.panel)
            .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
    private func showReview(_ visible: Bool) {
        EbbMotion.disclose(reduceMotion: reduceMotion) { reviewingChanges = visible }
        if !visible { reviewButtonFocused = true }
    }
    private func read() { if let settings = store.settings { state.accept(settings) } }
    private func chooseFolder() async -> String? {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true; picker.canChooseFiles = false; picker.prompt = "Choose folder"
        return await picker.begin() == .OK ? picker.url?.path : nil
    }
}
