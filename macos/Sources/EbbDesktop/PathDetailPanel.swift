import EbbCore
import SwiftUI

struct PathDetailPanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: PathDetailState
    let path: String
    var layout: PathDetailLayout = .standard
    let dismiss: () -> Void
    let retry: () -> Void
    var review: () -> Void = {}
    @State private var showsLocation = false
    @State private var showsNote = false

    private var item: FileItem? { state.phase.details?.item }
    private var name: String { item?.name ?? DiskFormat.locationName(path) }
    private var selected: Bool { store.selectedPaths.contains(path) }
    private var subtitle: String {
        guard let details = state.phase.details else { return "Details" }
        let kind = details.item.kind == "dir" ? "Folder details" : "File details"
        let count = details.findings.count
        return count == 0 ? kind : "\(kind) · \(count) \(count == 1 ? "finding" : "findings")"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch state.phase {
                    case .idle, .loading:
                        ProgressView("Reading details…").frame(maxWidth: .infinity, minHeight: 180)
                    case .unavailable:
                        message("Connect to read details", description: "Close this window and reconnect to ebb, then try again.")
                    case .failed(let error):
                        message("Details could not be read", description: error)
                        Button("Retry", action: retry)
                    case .loaded(let details):
                        contents(details)
                    }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }.background(EbbTheme.panel)
            Divider()
            actions
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .font(.system(size: 14)).foregroundStyle(EbbTheme.ink)
        .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: item?.kind == "dir" ? "folder.fill" : "doc")
                .font(.system(size: 25, weight: .medium)).foregroundStyle(EbbTheme.tide)
                .frame(width: 50, height: 50)
                .background(EbbTheme.tide.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 5) {
                Text(name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle).help(name)
                Text(subtitle)
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button("Done", action: dismiss).keyboardShortcut(.cancelAction)
        }.frame(height: 66).padding(.horizontal, 24).padding(.vertical, 18)
    }

    @ViewBuilder private func contents(_ details: PathExplanation) -> some View {
        if details.item.kind == "dir" {
            HStack(alignment: .top, spacing: 32) {
                VStack(alignment: .leading, spacing: 22) {
                    PathDetailSummary(item: details.item, stacked: true)
                    location
                }.frame(width: 220, alignment: .leading)
                PathFolderAnalysis(state: state, client: store.client, path: path).frame(maxWidth: .infinity)
            }
            if !details.biggest.isEmpty { largestItems(details.biggest) }
        } else {
            PathDetailSummary(item: details.item)
            location
        }
        if !details.findings.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                Text("What ebb found").font(EbbTheme.heading)
                ForEach(details.findings) { finding in
                    DisclosureGroup {
                        FindingDetailView(store: store, finding: finding).padding(.top, 14)
                    } label: {
                        HStack(spacing: 12) {
                            Text(finding.title).fontWeight(.medium).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(finding.title)
                            Spacer(minLength: 0)
                            EbbBadge(text: finding.safety)
                        }
                    }
                }
            }
        }
        if store.status?.askAvailable == true {
            DisclosureGroup {
                AskView(client: store.client, target: ["path": path]).padding(.top, 14)
            } label: { Label("Ask about this", systemImage: "sparkles") }
        }
        Divider()
        if showsNote || !(details.item.note ?? "").isEmpty {
            NoteEditor(client: store.client, key: "path:\(path)", initial: details.item.note ?? "").id(path)
        } else {
            Button { showsNote = true } label: { Label("Add a note", systemImage: "square.and.pencil") }
                .buttonStyle(.borderless)
        }
    }

    private var location: some View {
        DisclosureGroup(isExpanded: $showsLocation) {
            Text(path).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
        } label: {
            HStack(spacing: 16) {
                Text("Location").fontWeight(.semibold)
                Text(URL(fileURLWithPath: path).deletingLastPathComponent().path)
                    .foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle)
            }
        }
    }

    private func largestItems(_ items: [FileItem]) -> some View {
        DisclosureGroup("Largest items") {
            VStack(spacing: 14) {
                ForEach(items) { child in
                    HStack(spacing: 14) {
                        Text(child.name).lineLimit(1).truncationMode(.middle).help(child.path)
                        Spacer(minLength: 0)
                        Text(DiskFormat.bytes(child.alloc)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                        Button { store.reveal(child.path) } label: { Image(systemName: "arrow.up.forward.square") }
                            .buttonStyle(.borderless).accessibilityLabel("Show \(child.name) in Finder")
                    }
                }
            }.padding(.top, 14)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button { store.reveal(path) } label: { Label("Show in Finder", systemImage: "arrow.up.forward.square") }
                .disabled(item == nil)
            if item?.kind == "dir" {
                Button("Browse folder") { dismiss(); Task { await store.openFolder(path) } }
            }
            Spacer(minLength: 16)
            if item?.cloudProtected == true {
                Label(CloudCleanup.title, systemImage: CloudCleanup.symbol)
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                    .help(CloudCleanup.explanation)
            }
            if selected {
                Button("Remove from cleanup") {
                    store.togglePath(path, cloudProtected: item?.cloudProtected == true)
                }.disabled(item == nil)
            }
            if item?.cloudProtected != true {
                if selected {
                    let count = store.selectedPaths.count + store.selectedFindings.count
                    Button(action: review) {
                        Text("Review \(count.formatted()) selected").frame(minWidth: 144)
                    }.buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(item == nil || store.client == nil || store.status?.last == nil || store.working)
                        .help("See every selected item and its cleanup action before confirming.")
                } else {
                    Button { store.togglePath(path, cloudProtected: item?.cloudProtected == true) } label: {
                        Text("Add to cleanup").frame(minWidth: 144)
                    }.buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(item == nil)
                }
            }
        }.padding(.horizontal, 24).frame(height: 70)
    }

    private func message(_ title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(EbbTheme.heading)
            Text(description).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
