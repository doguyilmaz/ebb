import EbbCore
import EbbRuntime
import SwiftUI

struct SimilarImagesView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var choices: ImageSearchChoices
    let owner: ImageSearch
    var kind: ImageCatalogRequest.Kind? = nil
    @State private var details = false
    @State private var coverage = false
    @State private var exactSearch: VisualExactSearch?
    private var result: ImageCatalogComparisonResult? { owner.phase.displayed }
    private var isPDF: Bool { kind == .pdf }
    private var unavailable: Int { (result?.catalogSkipped.count ?? 0) + (result?.comparison.skipped.count ?? 0) }
    var body: some View {
        let status = ImageSearchStatus(owner.phase, isPDF: isPDF)
        let supported = store.supportsVisualSearch(kind) && store.client != nil
        let canChoose = supported && !store.working && !choices.choosing
        let earlier = result.map { $0.summary.root != choices.folder || $0.comparison.reference.path != choices.reference } ?? false
        let type = isPDF ? "PDF" : "image"
        let plural = isPDF ? "PDFs" : "images"
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                selection(title: "Folder", value: choices.folder.map(DiskFormat.locationName) ?? "Choose a folder", symbol: "folder", disabled: !canChoose) { Task { await store.chooseImageFolder(kind: kind) } }
                selection(title: "Reference " + type, value: choices.reference.map { URL(fileURLWithPath: $0).lastPathComponent } ?? (isPDF ? "Choose a PDF" : "Choose an image"),
                          symbol: isPDF ? "doc.richtext" : "photo", disabled: !canChoose || choices.folder == nil || choices.needsFolderReselection) { Task { await store.chooseImageReference(kind: kind) } }
                if owner.isBusy {
                    Button("Stop search") {
                        if case .cancelling = owner.phase { return }
                        if owner.isBusy { owner.cancel() }
                    }.buttonStyle(EbbButtonStyle()).frame(width: 140)
                } else {
                    Button(result == nil || earlier ? "Compare " + plural : "Compare again") {
                        if let folder = choices.folder, let reference = choices.reference { store.findSimilarVisuals(in: folder, referencePath: reference, kind: kind) }
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).frame(width: 140)
                        .disabled(!canChoose || choices.needsFolderReselection || choices.folder == nil || choices.reference == nil)
                }
            }.frame(height: 68).padding(.horizontal, 24)
            HStack(spacing: 10) {
                if owner.isBusy { ProgressView().controlSize(.small).frame(width: 16) }
                Text(supported ? (choices.needsFolderReselection && !owner.isBusy ? "Disk disconnected · choose the folder again" : status.title) : "Reconnect to an updated ebb engine to compare \(plural).")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                Spacer(minLength: 8)
                if earlier, let result {
                    let reference = result.comparison.reference.path
                    Label {
                        Text("Earlier · \(URL(fileURLWithPath: reference).lastPathComponent)")
                            .lineLimit(1).truncationMode(.middle)
                    } icon: { Image(systemName: "clock.arrow.circlepath") }
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: 260, alignment: .trailing)
                    .help("Showing the earlier comparison of \(reference) in \(result.summary.root).")
                    .accessibilityLabel("Earlier comparison of \(reference) in \(result.summary.root)")
                }
                if !supported { Button("Reconnect") { Task { await store.reconnect() } }.buttonStyle(.borderless).disabled(store.working) }
                Button { details = true } label: { Image(systemName: "info.circle") }.buttonStyle(.borderless).accessibilityLabel("Comparison details")
                    .popover(isPresented: $details) {
                        WorkspaceScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                Text(status.detail).font(.system(size: 14)).textSelection(.enabled)
                                if let result, result.id == owner.disconnectedResultID {
                                    Text("This comparison is from a disconnected disk. Already loaded previews and recorded locations remain available.")
                                        .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                                }
                                if let result {
                                    PathDetailLocation(path: result.summary.root, showsFullPath: true, title: "Compared folder")
                                    PathDetailLocation(path: result.comparison.reference.path, showsFullPath: true, title: "Compared reference")
                                }
                            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(width: 400, height: result == nil ? 180 : 260)
                    }
            }.frame(height: 40).padding(.horizontal, 24)
            if let result {
                ImageComparisonWorkspace(result: result, projection: choices.projection(for: result), choices: choices, owner: owner, reveal: store.reveal)
                    .padding(.horizontal, 24).padding(.bottom, 14)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: isPDF ? "doc.on.doc" : "photo.stack").font(.system(size: 44, weight: .light)).foregroundStyle(EbbTheme.tide)
                    Text(choices.reference == nil ? (isPDF ? "Find versions of a PDF" : "Find another perspective") : "Ready to compare").font(EbbTheme.title)
                    Text(isPDF ? "Choose a reference PDF of up to 12 pages.\nCompare it with PDFs that have the same number of pages." :
                                 "Explore edits, exports and different versions of an image.\nChoose a reference inside your folder to get started.")
                        .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 24).padding(.bottom, 14)
            }
            HStack(spacing: 12) {
                Label("Visual resemblance · no files selected for removal", systemImage: "eye").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                Spacer(minLength: 6)
                if store.supportsVisualExactSearch && result != nil {
                    Button("Check exact copies…") { exactSearch = store.visualExactSearch() }
                        .buttonStyle(.borderless).disabled(store.visualExactSearch() == nil)
                        .help("Search this folder for byte-identical copies of a compared file.")
                }
                if let result, unavailable > 0 || result.summary.incompleteDirectories > 0 || result.summary.problems > 0 {
                    Button("Coverage details") { coverage = true }.buttonStyle(.borderless)
                        .popover(isPresented: $coverage) { ImageSearchCoverageView(result: result) }
                }
            }.frame(height: 36).padding(.horizontal, 24).background(EbbTheme.panel)
        }.sheet(item: $exactSearch) { selection in
            VisualExactSearchSheet(selection: selection, search: { source in
                try await store.startVisualExactSearch(selection, source: source)
            }, close: { exactSearch = nil })
        }
    }
    private func selection(title: String, value: String, symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 22, weight: .regular)).foregroundStyle(EbbTheme.tide).frame(width: 28)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    Text(value).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: 66)
                .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(EbbTheme.line, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 11))
        }.buttonStyle(.plain).disabled(disabled).accessibilityLabel(title + ": " + value)
    }
}
