import SwiftUI

struct MaintenanceView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: MaintenanceState
    @State private var reviewing = false
    init(store: EbbStore) { self.store = store; state = store.maintenanceState }

    var body: some View {
        VStack(spacing: 0) {
            EbbPageHeading(title: "Maintenance", subtitle: "Help previews and search work as expected.")
                .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 18) {
                        Image(systemName: "photo.on.rectangle.angled").font(.system(size: 25, weight: .medium))
                            .foregroundStyle(EbbTheme.blue).frame(width: 42, height: 42)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Finder previews").font(.system(size: 20, weight: .semibold))
                            Text("Refresh generated thumbnails and Quick Look previews.")
                                .font(.system(size: 15)).foregroundStyle(EbbTheme.muted)
                            previewStatus
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Button("Review refresh…") { reviewing = true }.disabled(store.working)
                            .padding(.top, 5)
                    }.padding(.vertical, 24)
                    Divider()
                    HStack(alignment: .top, spacing: 18) {
                        Image(systemName: "magnifyingglass").font(.system(size: 25, weight: .medium))
                            .foregroundStyle(EbbTheme.violet).frame(width: 42, height: 42)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Spotlight search").font(.system(size: 20, weight: .semibold))
                            Text("Missing files in search? Check which content Spotlight includes, then rebuild the affected folder’s index if needed.")
                                .font(.system(size: 15)).foregroundStyle(EbbTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Indexing can take time. Search results may be incomplete while it runs.")
                                .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Link("Apple’s guide ↗", destination: URL(string: "https://support.apple.com/en-us/102321")!)
                            .font(.system(size: 14, weight: .medium)).padding(.top, 6)
                    }.padding(.vertical, 28)
                    Divider()
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Apps starting in the background?").font(.system(size: 16, weight: .medium))
                            Text("Review their helpers and where they come from.").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                        }
                        Spacer(minLength: 12)
                        Button("Background items") { store.section = .background }
                    }.padding(.vertical, 28)
                }.frame(maxWidth: 980, alignment: .leading).padding(.horizontal, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }.sheet(isPresented: $reviewing) {
            MaintenanceReviewView(demo: store.status?.sandboxed != false) {
                Task { await store.refreshFinderPreviews() }
            }
        }
    }

    private var previewStatus: some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if state.phase.isRunning { ProgressView().controlSize(.small) }
                else if case .completed = state.phase { Image(systemName: "checkmark.circle").foregroundStyle(EbbTheme.tide) }
                else if case .failed = state.phase { Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.orange) }
                else { Image(systemName: "info.circle").foregroundStyle(EbbTheme.muted) }
            }.font(.system(size: 13)).frame(width: 16, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(state.phase.message).font(.system(size: 13)).foregroundStyle(statusColor)
                    .fixedSize(horizontal: false, vertical: true)
                if case .completed(let time) = state.phase {
                    Text(time.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }
            }
            Spacer(minLength: 0)
            Group {
                if state.phase.isRunning { Button("Stop") { state.requestStop() }.disabled(state.phase == .stopping) }
                else { Color.clear.accessibilityHidden(true) }
            }.frame(width: 60, height: 24)
        }.frame(minHeight: 58, alignment: .top).padding(.top, 4)
    }

    private var statusColor: Color {
        if case .failed = state.phase { EbbTheme.orange } else { EbbTheme.muted }
    }
}
