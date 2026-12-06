import EbbCore
import SwiftUI

struct DuplicateHistoryLocationsView: View {
    @ObservedObject var store: EbbStore
    let owner: EbbClient
    let operation: EbbCore.Operation
    let count: Int
    let close: () -> Void
    @State private var phase: Phase = .loading
    @State private var retry = 0

    private enum Phase {
        case loading
        case loaded([String])
        case unavailable
    }

    private var connected: Bool { store.client === owner }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Left out of cleanup").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text("These locations were recorded during review. The cleanup left them out.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
            }
            .padding(.horizontal, 24).padding(.vertical, 18)
            WorkspaceDivider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            WorkspaceDivider()
            HStack {
                Spacer()
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24).frame(height: 54)
        }
        .frame(width: 680, height: 460).background(EbbTheme.paper)
        .foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
        .task(id: retry) { await load() }
    }

    @ViewBuilder private var content: some View {
        if !connected {
            Text("The history connection changed. Reopen this record to view the locations.")
                .foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24)
        } else {
            switch phase {
            case .loading:
                ProgressView("Reading recorded locations…").controlSize(.small)
            case .loaded(let paths):
                DuplicatePlanKeptCopies(paths: paths, showsSearch: paths.count > 12, visible: true,
                                        disabled: false, recorded: true)
            case .unavailable:
                VStack(spacing: 12) {
                    Text("The recorded locations could not be loaded.").foregroundStyle(EbbTheme.secondary)
                    Button("Try again") { retry &+= 1 }
                }
            }
        }
    }

    private func load() async {
        guard connected else { return }
        phase = .loading
        do {
            let paths = try await owner.duplicateReviewLocations(planID: operation.planId, expectedCount: count)
            guard connected, !Task.isCancelled else { return }
            phase = .loaded(paths)
        } catch {
            guard connected, !Task.isCancelled else { return }
            phase = .unavailable
        }
    }
}
