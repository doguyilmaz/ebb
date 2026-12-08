import EbbCore
import SwiftUI

struct DesktopView: View {
    @ObservedObject var store: EbbStore
    @State private var activation = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var connectionKey: Int {
        switch store.connection {
        case .opening: 0
        case .failed: 1
        case .ready: 2
        }
    }

    var body: some View {
        Group {
            switch store.connection {
            case .opening:
                EbbOpeningView().onAppear { StartupTiming.mark(.openingAppeared) }
            case .failed(let message):
                EmptyState(title: "ebb could not open", message: message, symbol: "exclamationmark.triangle") {
                    Button("Try again") { Task { await store.connect() } }.buttonStyle(EbbButtonStyle(tone: .primary))
                    Button("Background service…") { store.showServiceSettings = true }.disabled(store.reviewPlan != nil)
                }
            case .ready:
                EbbWorkspaceView(store: store)
                    .onAppear { StartupTiming.mark(.workspaceAppeared) }
                    .task(id: store.section) { await store.load() }
                    .task(id: "\(store.status?.last?.id ?? "")|\(activation)") { await store.refreshCapacity() }
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                        store.capacityState.invalidate()
                        activation += 1
                        store.revalidateSavedLocationOnActivation()
                    }
            }
        }.animation(EbbMotion.fade(reduceMotion: reduceMotion), value: connectionKey)
            .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(EbbButtonStyle())
            .sheet(item: $store.reviewPlan, onDismiss: store.finishReviewDismissal) { plan in
                PlanReviewView(store: store, plan: plan, approveOnly: store.reviewOnly)
            }
            .sheet(isPresented: $store.showHelp) { NativeHelpView(store: store) }
            .sheet(isPresented: $store.showServiceSettings) { ServiceManagementView(store: store) }
            .sheet(isPresented: $store.showStoragePicker, onDismiss: { store.finishStoragePickerDismissal() }) { StorageLocationPicker(store: store) }
            .alert("Could not finish", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("OK") { store.error = nil }
            } message: { Text(store.error ?? "") }
    }
}
