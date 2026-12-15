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
    @State private var focusReviewOnOpen = false
    @State private var folderIssue: String?
    @FocusState private var reviewButtonFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let service: ServiceSettingsService?

    init(store: EbbStore, initialPage: PreferencesPage? = nil, service: ServiceSettingsService? = nil) {
        let page = initialPage ?? store.preferencesState.lastPage
        self.store = store; state = store.preferencesState; self.service = service
        _page = State(initialValue: page)
        _hasVisitedConnections = State(initialValue: page == .connections)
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
            }.padding(.horizontal, 24).frame(height: 76)
            VStack(spacing: 0) {
                categoryBar
                WorkspaceDivider()
                pages
                WorkspaceDivider()
                footer
            }.modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, 12)
        }.font(.system(size: 14)).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).buttonStyle(.bordered).controlSize(.large)
            .onAppear { read() }.onChange(of: store.settings) { _ in read() }
            .onChange(of: page) {
                state.lastPage = $0
                if $0 == .connections { hasVisitedConnections = true }
                if reviewingChanges { showReview(false) }
            }
            .onChange(of: state.dirty) { if !$0 && state.newerSettings == nil { reviewingChanges = false } }
            .onExitCommand { if reviewingChanges { showReview(false) } }
            .task { if store.settings == nil { await store.loadSettings() } }
    }

    private var categoryBar: some View {
        HStack(spacing: 12) {
            Picker("Settings category", selection: $page) {
                ForEach(PreferencesPage.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer(minLength: 0)
            if page != .connections && store.settings == nil && (store.client == nil || (store.pages.loadedSections.contains(.settings) && !store.loading)) {
                Label(store.client == nil ? "Connect to edit scan settings." : "Scan settings unavailable.", systemImage: "info.circle")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                if store.client != nil {
                    Button("Reload") { Task { await store.loadSettings() } }.controlSize(.small)
                }
            }
        }.frame(height: 42).padding(.horizontal, 16)
    }

    private var pages: some View {
        ZStack {
            if hasVisitedConnections {
                WorkspaceScrollView {
                    ServiceSettingsView(store: store, showsDiskInventory: page == .connections, service: service)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: 1200, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RetainedScrollVisibility(visible: page == .connections).frame(width: 0, height: 0))
                }.opacity(page == .connections ? 1 : 0)
                    .animation(EbbMotion.swapAnimation(reduceMotion: reduceMotion), value: page == .connections)
                    .transition(EbbMotion.swap(reduceMotion: reduceMotion))
                    .allowsHitTesting(page == .connections)
                    .accessibilityHidden(page != .connections).disabled(page != .connections)
            }
            if page == .protection {
                PreferencesProtectionPane(state: state, folderIssue: folderIssue) { Task { await chooseFolder(for: .protection) } }
                    .disabled(!engineEditable).padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: 1200, maxHeight: .infinity, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(EbbMotion.swap(reduceMotion: reduceMotion))
            } else if page != .connections {
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch page {
                        case .general:
                            PreferencesGeneralPane(state: state, appearance: $appearance, showMenuBar: $showMenuBar, engineEditable: engineEditable) { page = .connections }
                        case .scanning:
                            PreferencesScanPane(state: state) { Task { await chooseFolder(for: .scanning) } }.disabled(!engineEditable)
                        case .protection, .connections: EmptyView()
                        }
                    }.padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: 1200, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                }.id(page).transition(EbbMotion.swap(reduceMotion: reduceMotion))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(reviewingChanges ? 0 : 1)
            .disabled(reviewingChanges).accessibilityHidden(reviewingChanges)
            .overlay {
                if reviewingChanges {
                    PreferencesReviewPane(state: state, focusOnOpen: focusReviewOnOpen) { showReview(false) }
                        .transition(.opacity)
                }
            }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(state.saving ? "Saving scan preferences…" : state.validationSummary != nil ? "Check highlighted values" : state.newerSettings != nil ? "Saved preferences changed" : state.saveError != nil ? "Save needs attention" : state.dirty ? "Unsaved scan preferences" : state.saved ? "Preferences saved" : "Scan and protection preferences")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(state.saveError != nil || state.validationSummary != nil || state.newerSettings != nil ? EbbTheme.orange : EbbTheme.ink)
                    if state.saving { ProgressView().controlSize(.small) }
                }.frame(height: 18, alignment: .leading)
                Text(footerHint)
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 36, alignment: .topLeading)
                    .help(footerHint)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                if let invalidPage = state.firstInvalidPage {
                    Button("Show") { reviewingChanges = false; page = invalidPage }.buttonStyle(.borderless)
                        .accessibilityLabel("Show invalid preference")
                } else if (state.dirty || state.newerSettings != nil) && !reviewingChanges {
                    Button(state.newerSettings == nil ? "Review changes" : "Review update") { showReview(true) }.buttonStyle(.borderless)
                        .foregroundStyle(EbbTheme.tide).focused($reviewButtonFocused)
                }
            }.frame(width: 110, height: 28).fixedSize()
            Button("Discard changes") { state.discardChanges() }.fixedSize().disabled(!state.dirty || state.saving)
            Button("Save preferences") { Task { await state.save(using: store) } }
                .buttonStyle(.borderedProminent).tint(EbbTheme.tideFill).fixedSize()
                .disabled(!state.dirty || state.draft == nil || state.saving || state.newerSettings != nil || store.client == nil)
        }.padding(.horizontal, 16).frame(height: 76)
    }

    private var footerHint: String {
        if state.saving { return "Waiting for the engine to confirm your changes." }
        if let summary = state.validationSummary { return summary }
        if state.newerSettings != nil { return "Review the latest saved values." }
        if state.saveError != nil { return "Your edits are still here. Review the save details." }
        if state.dirty && store.client == nil { return "Reconnect to save your edits." }
        if state.dirty { return "Save all edits together." }
        if state.saved { return "Your scan and protection settings are up to date." }
        if page == .scanning { return "The default location and worker count apply to your next scan." }
        if page == .protection { return "Save to apply folder rules." }
        if page == .connections { return "Service and access changes apply when you confirm them." }
        return "Save to apply changes to space reminders."
    }
    private func showReview(_ visible: Bool) {
        let keyboardAction = NSApp.currentEvent?.type == .keyDown
        if visible { focusReviewOnOpen = keyboardAction }
        EbbMotion.disclose(reduceMotion: reduceMotion) { reviewingChanges = visible }
        if !visible && keyboardAction { reviewButtonFocused = true }
    }
    private func read() { if let settings = store.settings { state.accept(settings) } }
    private func chooseFolder(for destination: PreferencesPage) async {
        guard engineEditable else { return }
        let client = store.client
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true; picker.canChooseFiles = false; picker.prompt = "Choose folder"
        guard await picker.begin() == .OK, let url = picker.url, page == destination,
              engineEditable, store.client === client else { return }
        if destination == .scanning {
            state.root = url.path
            return
        }
        do {
            let pattern = try ProtectionRule.folderPattern(url: url, supportsEscaping: store.supportsEscapedProtection)
            state.addProtection(pattern)
            folderIssue = nil
        } catch {
            folderIssue = error.localizedDescription
        }
    }
}
