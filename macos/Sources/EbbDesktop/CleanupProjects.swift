import EbbCore
import SwiftUI

struct CleanupProject: Identifiable, Sendable {
    let id: FilePathKey
    var bytes: UInt64 = 0
    var artifacts: [String] = []

    private mutating func append(_ name: String, bytes: UInt64) {
        artifacts.append(name)
        self.bytes = self.bytes.addingBytes(bytes)
    }

    static func grouped(_ findings: [FindingView]) -> [Self] {
        var projects: [FilePathKey: Self] = [:]
        var seen = Set<FilePathKey>()
        for finding in findings where finding.category == "stale-project" {
            for target in finding.targets {
                if Task.isCancelled { return [] }
                let path = target.path.utf8
                guard path.first == 47, let end = path.lastIndex(of: 47), end != path.startIndex,
                      path.last != 47, seen.insert(FilePathKey(path: target.path)).inserted else { continue }
                let parent = FilePathKey(path: String(decoding: path[..<end], as: UTF8.self))
                let name = String(decoding: path[path.index(after: end)...], as: UTF8.self)
                projects[parent, default: Self(id: parent)].append(name, bytes: target.bytes)
            }
        }
        return projects.values.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
    }
}

struct CleanupProjects: View {
    let findings: [FindingView]
    let scope: CleanupReviewScope
    let open: (String) -> Void
    @State private var projects: [CleanupProject]?

    var body: some View {
        Group {
            if let projects {
                WorkspaceScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(projects) { project in
                            Button { open(project.id.path) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "folder").foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(verbatim: project.id.path).font(EbbTheme.body.weight(.medium))
                                            .lineLimit(1).truncationMode(.middle)
                                        Text(verbatim: project.artifacts.sorted().joined(separator: " · "))
                                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                    Text(DiskFormat.bytes(project.bytes)).font(EbbTheme.body).monospacedDigit().fixedSize()
                                    Image(systemName: "chevron.right").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                                }.padding(.horizontal, 10).padding(.vertical, 12).contentShape(Rectangle())
                            }.buttonStyle(EbbSurfaceButtonStyle()).help("Browse " + project.id.path)
                            WorkspaceDivider()
                        }
                    }.padding(.horizontal, 14)
                }
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: scope) {
            projects = nil
            let work = Task.detached(priority: .userInitiated) { [findings] in CleanupProject.grouped(findings) }
            let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            if !Task.isCancelled { projects = result }
        }
    }
}
