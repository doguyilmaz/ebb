import EbbCore
import SwiftUI

struct AppConfigurationReferencesView: View {
    struct Report: Decodable {
        struct Location: Decodable, Hashable {
            let path: String
            let line: Int
        }
        let operationId: String
        let originalPath: String
        let locations: [Location]
        let filesChecked: Int
        let filesSkipped: Int
        let limited: Bool
    }

    private enum Phase {
        case checking, received(Report), locationInUse, unavailable, failed
    }

    @ObservedObject var store: EbbStore
    let owner: EbbClient
    let operation: EbbCore.Operation
    let close: () -> Void
    @State private var phase: Phase = .checking
    @State private var retry = 0
    private var connected: Bool { store.client === owner }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Configuration references").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text(operation.path).font(EbbTheme.mono).lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled).help(operation.path)
                Text("Checks shell startup files and selected tool settings for this path. Results show mentions, including comments.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(24)
            WorkspaceDivider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            WorkspaceDivider()
            HStack {
                if connected, case .received(let report) = phase {
                    Text(checkSummary(report)).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 12)
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 24).frame(height: 54)
        }.frame(width: 650, height: 450)
            .background(EbbTheme.paper).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
            .task(id: retry) { await read() }
    }

    @ViewBuilder private var content: some View {
        if !connected {
            Text("The connection changed. Reopen the record to check again.").foregroundStyle(EbbTheme.secondary)
        } else {
            switch phase {
            case .checking: ProgressView("Checking settings…").controlSize(.small)
            case .received(let report):
                if report.locations.isEmpty {
                    Text(report.filesChecked == 0 && report.filesSkipped == 0
                         ? "No supported settings files were found." : "No references found in the checked files.")
                        .foregroundStyle(EbbTheme.secondary)
                } else {
                    locations(report.locations)
                }
            case .locationInUse:
                Text("The original app location is in use again.").foregroundStyle(EbbTheme.secondary)
            case .unavailable:
                Text("This completed removal record could not be verified.").foregroundStyle(EbbTheme.secondary)
            case .failed:
                VStack(spacing: 12) {
                    Text("The settings couldn’t be checked.").foregroundStyle(EbbTheme.secondary)
                    Button("Try again") { retry &+= 1 }
                }
            }
        }
    }

    private func locations(_ rows: [Report.Location]) -> some View {
        WorkspaceScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows, id: \.self) { row in
                    HStack(alignment: .top, spacing: 16) {
                        Text(row.path).font(EbbTheme.mono).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Line \(row.line.formatted())").font(EbbTheme.caption).monospacedDigit()
                            .foregroundStyle(EbbTheme.secondary).fixedSize()
                    }.padding(.vertical, 12)
                    WorkspaceDivider()
                }
            }.padding(.horizontal, 24)
        }
    }

    private func checkSummary(_ report: Report) -> String {
        var status = "\(report.filesChecked.formatted()) checked"
        if report.filesSkipped > 0 { status += " · \(report.filesSkipped.formatted()) unavailable" }
        if report.limited { status += " · More matches may remain" }
        return status
    }

    private func read() async {
        guard connected else { return }
        phase = .checking
        do {
            let report: Report = try await owner.get("/ops/\(operation.id)/configuration-references")
            guard connected, !Task.isCancelled else { return }
            phase = report.operationId == operation.id && report.originalPath == operation.path ? .received(report) : .unavailable
        } catch {
            guard connected, !Task.isCancelled else { return }
            if case EbbClientError.http(_, _, let code) = error {
                if code == "app-location-in-use" { phase = .locationInUse; return }
                if code == "app-removal-record-unavailable" { phase = .unavailable; return }
            }
            phase = .failed
        }
    }
}
