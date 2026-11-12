import EbbCore
import SwiftUI

struct PathDetailView: View {
    @ObservedObject var store: EbbStore
    let path: String
    @Environment(\.dismiss) private var dismiss
    @State private var details: PathExplanation?
    @State private var ages: AgeDistribution?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(URL(fileURLWithPath: path).lastPathComponent).font(EbbTheme.strong(20))
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(22)
            Divider()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(path).font(EbbTheme.mono(11)).textSelection(.enabled)
                    if let details {
                        HStack {
                            Text(DiskFormat.bytes(details.item.alloc)).font(EbbTheme.number(32))
                            Spacer()
                            Text("\(details.item.files.formatted()) \(details.item.files == 1 ? "file" : "files")").foregroundStyle(EbbTheme.muted)
                        }
                        HStack {
                            Button("Show in Finder") { store.reveal(path) }
                            if details.item.kind == "dir" {
                                Button("Open folder") { dismiss(); Task { await store.openFolder(path) } }
                            }
                            Button(store.selectedPaths.contains(path) ? "Remove from cleanup" : "Add to cleanup") { store.togglePath(path) }
                        }
                        if let ages { AgeChartView(buckets: ages.buckets) }
                        ForEach(details.findings) { finding in
                            EbbCard {
                                Text(finding.title).font(EbbTheme.strong(14))
                                EbbBadge(text: finding.safety)
                                FindingDetailView(store: store, finding: finding)
                            }
                        }
                        if store.status?.askAvailable == true { AskView(client: store.client, target: ["path": path]) }
                        NoteEditor(client: store.client, key: "path:\(path)", initial: details.item.note ?? "")
                    } else if let error {
                        Text(error).foregroundStyle(EbbTheme.orange)
                        Button("Retry") { Task { await load() } }
                    } else { ProgressView("Reading details…").frame(maxWidth: .infinity).padding(30) }
                }.padding(22)
            }
        }.frame(width: 720, height: 650).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle()).task(id: path) { await load() }
    }

    private func load() async {
        guard let client = store.client else { return }
        error = nil
        do {
            let value: PathExplanation = try await client.get(DiskFormat.query("/explain", ["path": path]))
            try Task.checkCancellation()
            details = value
            if value.item.kind == "dir" { ages = try await client.get(DiskFormat.query("/ages", ["path": path])) }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
