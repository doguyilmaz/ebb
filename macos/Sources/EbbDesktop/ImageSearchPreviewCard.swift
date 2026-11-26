import EbbRuntime
import SwiftUI

struct ImageSearchPreviewCard: View {
    let request: DuplicatePreviewRequest
    let role: String
    let folder: String
    let reveal: (String) -> Void
    let showLocation: () -> Void
    let viewportLink: DuplicateImageViewportLink?
    @StateObject private var preview: DuplicatePreviewState
    init(request: DuplicatePreviewRequest, role: String, folder: String, cache: DuplicatePreviewCache, owner: ImageSearch,
         resultID: String, reveal: @escaping (String) -> Void, showLocation: @escaping () -> Void,
         viewportLink: DuplicateImageViewportLink? = nil) {
        self.request = request; self.role = role; self.folder = folder; self.reveal = reveal
        self.showLocation = showLocation
        self.viewportLink = viewportLink
        _preview = StateObject(wrappedValue: DuplicatePreviewState(load: { [weak owner] request in
            guard let owner else { throw CancellationError() }
            return try await owner.loadPreview(request, resultID: resultID)
        }, cache: request.isPDF ? nil : cache, request: request))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(role).font(.system(size: 14, weight: .semibold)).foregroundStyle(role == "Reference" ? EbbTheme.tide : EbbTheme.ink)
                Spacer(minLength: 4)
                Button("Location", action: showLocation)
                    .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
                    .help("Show the full recorded path")
                    .accessibilityLabel("Show recorded location of \(role.lowercased()) file")
                Button { reveal(request.path) } label: { Image(systemName: "arrow.up.forward.square") }
                    .buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show \(role.lowercased()) file in Finder")
            }.frame(height: 24)
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(EbbTheme.paper)
                switch preview.phase {
                case .idle, .loading: ProgressView().controlSize(.small).accessibilityLabel("Reading \(role.lowercased()) preview")
                case .ready(let image, _) where preview.pageNumber == request.page:
                    DuplicatePreviewCanvas(image: image, role: role, contentID: preview.contentID, inspect: { preview.improveDetail() },
                        viewportLink: viewportLink, viewportRequest: viewportLink == nil ? nil : request).padding(8)
                case .ready:
                    ProgressView().controlSize(.small).accessibilityLabel("Reading \(role.lowercased()) page \(request.page)")
                case let .failed(message, retry):
                    VStack(spacing: 10) {
                        Image(systemName: "photo.badge.exclamationmark").font(.system(size: 26))
                        Text(message).font(.system(size: 13)).multilineTextAlignment(.center)
                        if retry != nil {
                            Button("Try preview again") { preview.retryPreview() }.buttonStyle(.borderless)
                        }
                    }.foregroundStyle(EbbTheme.secondary).padding(18)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) {
                    if preview.isLoadingDetail { ProgressView().controlSize(.small).padding(10) }
                    else if let failure = preview.detailFailure {
                        Button { preview.retryDetail() } label: { Image(systemName: "exclamationmark.circle") }.buttonStyle(.borderless).padding(10).help(failure)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                Text(URL(fileURLWithPath: request.path).lastPathComponent).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(folder).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                    .accessibilityLabel((request.path as NSString).deletingLastPathComponent)
                HStack {
                    Text(DiskFormat.bytes(request.logicalBytes)).monospacedDigit()
                    Spacer(minLength: 8)
                    Text(DiskFormat.fileDate(request.modified)).lineLimit(1)
                }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            }.frame(height: 64, alignment: .topLeading).help(request.path)
                .accessibilityElement(children: .contain).accessibilityLabel(role + " file details")
        }.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { preview.start(request) }
            .onChange(of: request) { preview.start($0) }
            .onDisappear { preview.cancel() }
    }
}
