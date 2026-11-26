import EbbCore
import EbbRuntime
import SwiftUI

struct AppInstallerReceiptDetails: View {
    private enum Phase {
        case idle, reading, ready(ApplicationInstallerReceiptReport), unavailable
    }

    private static let reader = ApplicationInstallerReceiptReader()
    private let app: ApplicationMetadata
    private let previous: Bool
    private let isDemo: Bool
    private let read: @Sendable (ApplicationMetadata) async throws -> ApplicationInstallerReceiptReport
    @State private var expanded: Bool
    @State private var phase = Phase.idle
    @State private var attempt = 0

    init(app: ApplicationMetadata, previous: Bool, isDemo: Bool, expanded: Bool = false,
         read: (@Sendable (ApplicationMetadata) async throws -> ApplicationInstallerReceiptReport)? = nil) {
        self.app = app
        self.previous = previous
        self.isDemo = isDemo
        self.read = read ?? { app in try await Self.reader.read(app) }
        _expanded = State(initialValue: expanded)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            if expanded {
                contents.padding(.top, 10).frame(maxWidth: .infinity, alignment: .leading)
            }
        } label: {
            Text("Installer receipts").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder private var contents: some View {
        if previous {
            Text("Check this app’s files again to look up its current locations.").foregroundStyle(EbbTheme.muted)
        } else if isDemo {
            Text("Installer receipts are unavailable in Demo.").foregroundStyle(EbbTheme.muted)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                switch phase {
                case .idle, .reading:
                    ProgressView("Checking installer receipts…").controlSize(.small)
                case .unavailable:
                    Text("Installer receipts couldn’t be checked.").foregroundStyle(EbbTheme.muted)
                    Button("Try again") { attempt += 1 }
                case .ready(let report):
                    reportContents(report)
                }
            }.task(id: attempt) { await load() }
        }
    }

    private func reportContents(_ report: ApplicationInstallerReceiptReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let missed = ApplicationInstallerReceiptReport.Location.allCases.first(where: { !report.checkedLocations.contains($0) }) {
                Label("Couldn’t check " + missed.rawValue, systemImage: "exclamationmark.circle")
                    .foregroundStyle(EbbTheme.orange)
            }
            if report.receipts.isEmpty {
                Text(report.isComplete ? "No installer receipts list these locations." : "No receipt matched the location checked.")
            } else {
                ForEach(Array(report.receipts.enumerated()), id: \.offset) { _, receipt in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(receipt.packageID).font(EbbTheme.mono).textSelection(.enabled)
                        if let version = receipt.version { Text("Package version " + version).foregroundStyle(EbbTheme.muted) }
                        if let date = receipt.installedAt {
                            Text("Recorded installation " + date.formatted(date: .abbreviated, time: .omitted))
                                .foregroundStyle(EbbTheme.muted)
                        }
                        Text(receipt.locations.map(\.rawValue).joined(separator: " · ")).foregroundStyle(EbbTheme.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Text("Checked " + report.checkedLocations.map(\.rawValue).joined(separator: " and ") + " · " + report.checkedAt.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(EbbTheme.muted)
            Text("These records describe installation history. Cleanup reviews verify the current files separately.")
                .foregroundStyle(EbbTheme.muted)
            Button("Check again") { attempt += 1 }
        }.font(EbbTheme.caption)
    }

    private func load() async {
        guard !previous, !isDemo else { return }
        phase = .reading
        do {
            let report = try await read(app)
            try Task.checkCancellation()
            phase = .ready(report)
        } catch {
            if !Task.isCancelled { phase = .unavailable }
        }
    }
}
