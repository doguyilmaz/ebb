import AppKit
import SwiftUI

struct PackageInspector: View {
    @ObservedObject var state: PackageBrowserState
    let entry: PackageEntry
    let open: (String) -> Void
    let reveal: (String) -> Void
    @State private var versions = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text(entry.kind).font(.system(size: 13, weight: .medium)).foregroundStyle(entry.isCache ? EbbTheme.orange : EbbTheme.tide)
                Text(entry.name).font(.system(size: 20, weight: .semibold)).lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(entry.name)
                    .frame(height: 50, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(DiskFormat.bytes(entry.bytes)).font(.system(size: 28, weight: .medium)).monospacedDigit()
                    if let copies = entry.copies { Text("across \(copies.formatted()) \(copies == 1 ? "copy" : "copies")").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                }
                HStack(spacing: 10) {
                    Text(entry.versions.isEmpty ? "Version unavailable" : entry.versions.prefix(3).joined(separator: " · ")).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                    Spacer(minLength: 0)
                    Button(entry.versions.count > 3 ? "All \(entry.versions.count) versions…" : "Details…") { versions = true }.fixedSize()
                        .popover(isPresented: $versions) { PackageVersionsView(entry: entry) }
                }.frame(height: 28)
            }.padding(22)
            Divider().opacity(0.5)
            if entry.isCache {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Available for future installs", systemImage: "archivebox").font(.system(size: 15, weight: .medium))
                    Text("Bun keeps these downloaded versions separately from your project dependencies. Projects may use a different version.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("To remove cache files, review their locations in Cleanup.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }.padding(22)
                Spacer(minLength: 0)
            } else {
                HStack {
                    Text("Project locations").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text("\(entry.projects.count.formatted()) reported").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }.padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 8)
                if entry.projects.isEmpty {
                    Text("No project locations were reported for this package.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).padding(22)
                    Spacer(minLength: 0)
                } else {
                    PackageLocationsList(state: state, open: open, reveal: reveal).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Divider().opacity(0.5)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Up to 20 project locations are reported per package. A project can contain multiple copies.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button("Open in Explorer") { if let path = state.selectedProject { open(path) } }.disabled(state.selectedProject == nil)
                        Button("Show in Finder") { if let path = state.selectedProject { reveal(path) } }.disabled(state.selectedProject == nil)
                        Button("Copy path") {
                            if let path = state.selectedProject { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string) }
                        }.disabled(state.selectedProject == nil)
                        Spacer(minLength: 0)
                    }
                }.padding(.horizontal, 22).padding(.vertical, 14)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(EbbTheme.panel.opacity(0.45))
            .onChange(of: entry.id) { _ in versions = false }
    }
}
