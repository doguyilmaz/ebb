import EbbCore
import SwiftUI

struct LiveFolderResponse: Decodable, Equatable, Sendable {
    let epoch: UInt64
    let folder: Folder?

    struct Folder: Decodable, Equatable, Sendable {
        let id: UInt32
        let bytes: UInt64
        let files: UInt32
        let matches: Int
        var folders: [Row]
    }

    struct Row: Decodable, Equatable, Sendable, Identifiable {
        let id: UInt32
        let name: String
        let bytes: UInt64
    }
}

struct LiveFolderTrail: Equatable {
    typealias Row = LiveFolderResponse.Row
    struct Level: Equatable {
        let row: Row
        let filter: String
    }

    private(set) var path: [Level] = []
    private(set) var folder: LiveFolderResponse.Folder?
    private(set) var filter = ""
    private var epoch: UInt64 = 0
    private var displayedFilter = ""

    var waitingForMatches: Bool { folder != nil && !filter.utf8.elementsEqual(displayedFilter.utf8) }

    func refreshDelay(attempt: Int) -> UInt64 {
        // A full walk can finish before the normal refresh interval.
        if folder == nil || (path.isEmpty && filter.isEmpty && folder?.folders.isEmpty == true) {
            switch attempt {
            case 0: return 60_000_000
            case 1: return 150_000_000
            case 2: return 350_000_000
            default: break
            }
        }
        return 800_000_000
    }

    var query: String {
        var parameters: [String: String] = [:]
        if let current = path.last {
            parameters = ["epoch": String(epoch), "folder": String(current.row.id)]
        }
        if !filter.isEmpty { parameters["q"] = filter }
        return parameters.isEmpty ? "/scans/preview" : DiskFormat.query("/scans/preview", parameters)
    }

    mutating func search(_ value: String) {
        var prefix = value.prefix(255)
        while prefix.utf8.count > 1024 { prefix = prefix.dropLast() }
        filter = String(prefix)
    }

    mutating func open(_ row: Row) {
        guard !waitingForMatches, folder?.folders.contains(where: { $0.id == row.id }) == true else { return }
        path.append(Level(row: row, filter: filter))
        filter = ""
        folder = nil
    }

    mutating func back() {
        guard let previous = path.popLast() else { return }
        filter = previous.filter
        folder = nil
    }

    mutating func accept(_ response: LiveFolderResponse, for request: String) {
        guard request == query else { return }
        if epoch != response.epoch {
            if epoch != 0 { self = Self() }
            epoch = response.epoch
        }
        guard epoch != 0, var next = response.folder, request == query, next.id == (path.last?.row.id ?? 0) else { return }
        // Keep a folder under the same pointer while its size changes.
        if let old = folder {
            var pending = next.folders.filter { row in !old.folders.contains { $0.id == row.id } }[...]
            next.folders = old.folders.compactMap { row in
                next.folders.first { $0.id == row.id } ?? pending.popFirst()
            } + pending
        }
        displayedFilter = filter
        folder = next
    }
}

extension EbbStore {
    var canPreviewScan: Bool {
        scanRunning && engineCapabilities.contains("live-folders-v1") && !liveScan.command.isPending
            && liveScan.progress?.phase != "checking-changes" && liveScan.progress?.phase != "analyzing"
    }
}

struct LiveFoldersView: View {
    let client: EbbClient
    let root: String
    @State private var trail = LiveFolderTrail()

    var body: some View {
        let request = trail.query
        let filtering = !trail.filter.isEmpty
        LiveFolderPanel(root: root, trail: $trail)
            .task(id: request) {
                if filtering { try? await Task.sleep(nanoseconds: 120_000_000) }
                var attempt = 0
                while !Task.isCancelled {
                    do {
                        let sample = try await client.get(request, as: LiveFolderResponse.self, timeout: 2)
                        guard !Task.isCancelled, request == trail.query else { return }
                        var updated = trail
                        updated.accept(sample, for: request)
                        if updated != trail { trail = updated }
                        guard trail.query == request else { return }
                    } catch {
                        guard !Task.isCancelled else { return }
                        guard request == trail.query else { return }
                        trail.accept(.init(epoch: 0, folder: nil), for: request)
                    }
                    try? await Task.sleep(nanoseconds: trail.refreshDelay(attempt: attempt))
                    attempt += 1
                }
            }
    }
}

struct LiveFolderPanel: View {
    let root: String
    @Binding var trail: LiveFolderTrail

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Live folders", systemImage: "waveform").foregroundStyle(EbbTheme.tide)
                Spacer()
                Text("Size so far").foregroundStyle(EbbTheme.secondary)
            }.font(EbbTheme.caption.weight(.medium))
            HStack(spacing: 8) {
                if !trail.path.isEmpty {
                    Button { trail.back() } label: {
                        Image(systemName: "chevron.left").frame(width: 24, height: 24)
                            .background(EbbTheme.raised, in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel("Back to parent folder")
                }
                Text(trail.path.last?.row.name ?? DiskFormat.locationName(root))
                    .font(EbbTheme.heading).truncationMode(.middle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(trail.folder.map { DiskFormat.bytes($0.bytes) } ?? "…")
                    .font(EbbTheme.heading).monospacedDigit().fixedSize()
            }.frame(height: 26).lineLimit(1)
            EbbSearchField(prompt: "Find a subfolder", text: Binding(
                get: { trail.filter }, set: { trail.search($0) }))
                .frame(height: 24)
            VStack(spacing: 0) {
                if let folder = trail.folder, !folder.folders.isEmpty {
                    ForEach(folder.folders) { row in
                        LiveFolderButton(row: row, total: folder.bytes) { trail.open(row) }
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "folder").font(EbbTheme.title).foregroundStyle(EbbTheme.tide)
                        Text(trail.folder == nil ? "Reading folders…" : trail.filter.isEmpty
                            ? "No subfolders with data yet" : "No matching subfolders yet")
                    }.font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }.frame(height: 205, alignment: .top)
            .disabled(trail.waitingForMatches)
            .accessibilityHidden(trail.waitingForMatches)
            .opacity(trail.waitingForMatches ? 0.5 : 1)
            WorkspaceDivider()
            HStack {
                Label("Read-only", systemImage: "lock")
                Spacer()
                if let folder = trail.folder, folder.matches > folder.folders.count {
                    Text("Top \(folder.folders.count) of \(folder.matches.formatted()) folders").monospacedDigit()
                } else if let folder = trail.folder {
                    Text(folder.files == 1 ? "1 file" : "\(folder.files.formatted()) files").monospacedDigit()
                }
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
        }
    }
}

private struct LiveFolderButton: View {
    let row: LiveFolderResponse.Row
    let total: UInt64
    let open: () -> Void
    @State private var hovered = false

    var body: some View {
        let tint = EbbTheme.palette[Int(row.id) % EbbTheme.palette.count]
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: "folder.fill").foregroundStyle(tint).accessibilityHidden(true)
                VStack(spacing: 5) {
                    HStack {
                        Text(row.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Text(DiskFormat.bytes(row.bytes)).monospacedDigit().fixedSize()
                    }.font(EbbTheme.body)
                    GeometryReader { geo in
                        Capsule().fill(EbbTheme.line)
                        Capsule().fill(tint).frame(width: geo.size.width * min(1, CGFloat(row.bytes) / CGFloat(max(1, total))))
                    }.frame(height: 3).accessibilityHidden(true)
                }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(EbbTheme.secondary).accessibilityHidden(true)
            }.padding(.horizontal, 6).frame(height: 41).contentShape(Rectangle())
                .background(hovered ? EbbTheme.hover : .clear, in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(row.name)
    }
}
