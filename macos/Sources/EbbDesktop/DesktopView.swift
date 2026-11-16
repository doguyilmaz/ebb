import EbbCore
import SwiftUI

struct DesktopView: View {
    @ObservedObject var store: EbbStore
    @State private var activation = 0
    var body: some View {
        Group {
            switch store.connection {
            case .opening:
                VStack(spacing: 12) {
                    Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 40, height: 40)
                    Text("Opening ebb").font(EbbTheme.strong(18))
                    ProgressView().controlSize(.small)
                    Text("Connecting to the engine on this Mac").foregroundStyle(EbbTheme.muted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                EmptyState(title: "ebb could not open", message: message, symbol: "exclamationmark.triangle") {
                    Button("Try again") { Task { await store.connect() } }.buttonStyle(EbbButtonStyle(tone: .primary))
                    Button("Background service…") { store.showServiceSettings = true }.disabled(store.reviewPlan != nil)
                }
            case .ready:
                EbbWorkspaceView(store: store).task(id: store.section) { if store.section != .apps { await store.load() } }
                    .task(id: "\(store.status?.last?.id ?? "")|\(activation)") { await store.refreshCapacity() }
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                        store.capacityState.invalidate()
                        activation += 1
                    }
            }
        }.font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(EbbButtonStyle())
            .sheet(item: $store.reviewPlan) { plan in PlanReviewView(store: store, plan: plan, approveOnly: store.reviewOnly) }
            .sheet(isPresented: $store.showHelp) { NativeHelpView(store: store) }
            .sheet(isPresented: $store.showServiceSettings) { ServiceManagementView(store: store) }
            .sheet(isPresented: $store.showStoragePicker, onDismiss: { store.finishStoragePickerDismissal() }) { StorageLocationPicker(store: store) }
            .alert("Could not finish", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("OK") { store.error = nil }
            } message: { Text(store.error ?? "") }
    }
}
