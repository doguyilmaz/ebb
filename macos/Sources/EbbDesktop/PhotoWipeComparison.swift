import AppKit
import EbbRuntime
import SwiftUI

struct PhotoWipeRequest: Hashable, Sendable {
    let resultID: String
    let reference: DuplicatePreviewRequest
    let candidate: DuplicatePreviewRequest
}

struct PhotoWipeComparison: View {
    let request: PhotoWipeRequest
    let available: Bool
    var root = "/"
    var showLocation: ((String, String) -> Void)? = nil
    var exit: (() -> Void)? = nil
    var takeDividerFocus: (() -> Void)? = nil
    let load: (PhotoWipeRequest) async throws -> [DuplicatePreview]

    private struct LoadID: Equatable {
        let available: Bool
        let retry: Int
    }

    private enum Phase {
        case reading
        case ready(reference: DuplicatePreview, candidate: DuplicatePreview)
        case failed(String, retryable: Bool)
    }

    @State private var phase: Phase = .reading
    @State private var fraction = 0.5
    @State private var retry = 0
    private let roleHeight: CGFloat = 24
    private let fileSpacing: CGFloat = 6

    private var pair: (reference: DuplicatePreview, candidate: DuplicatePreview)? {
        guard available, case let .ready(reference, candidate) = phase else { return nil }
        return (reference, candidate)
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geometry in
                let width = max(0, floor((geometry.size.width - 16) / 2))
                HStack(alignment: .top, spacing: 16) {
                    file(request.reference, comparedWith: request.candidate.path, role: "Reference",
                         ink: EbbTheme.tide, width: width, dimensions: pair?.reference.detail)
                    file(request.candidate, comparedWith: request.reference.path, role: "Comparison",
                         ink: EbbTheme.ink, width: width, dimensions: pair?.candidate.detail)
                }
            }.frame(height: roleHeight + fileSpacing + ImageComparisonFileDetails.photoHeight)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 12) {
                Text("Divider").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                PhotoDividerSlider(fraction: $fraction, available: canMove, exit: exit, takeFocus: takeDividerFocus)
                    .frame(minWidth: 0, maxWidth: .infinity)
                Text("Reference \(fraction.formatted(.percent))").font(EbbTheme.caption).monospacedDigit()
                    .foregroundStyle(EbbTheme.secondary).frame(width: 106, alignment: .trailing)
                    .accessibilityHidden(true)
            }.frame(height: 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: LoadID(available: available, retry: retry)) { await read() }
    }

    private var canMove: Bool {
        guard available, case .ready = phase else { return false }
        return true
    }

    @ViewBuilder private var content: some View {
        if !available {
            Text("Search again to verify both photos.").foregroundStyle(EbbTheme.secondary)
        } else {
            switch phase {
            case .reading:
                ProgressView("Reading both photos…").controlSize(.small)
            case .ready(let reference, let candidate):
                PhotoWipeCanvas(reference: reference.image, candidate: candidate.image, fraction: $fraction)
                    .accessibilityHidden(true)
            case .failed(let message, let retryable):
                VStack(spacing: 12) {
                    Text(message).multilineTextAlignment(.center).foregroundStyle(EbbTheme.secondary)
                    if retryable { Button("Try again") { retry &+= 1 } }
                }.padding(18)
            }
        }
    }

    private func file(_ file: DuplicatePreviewRequest, comparedWith other: String, role: String, ink: Color,
                      width: CGFloat, dimensions: String?) -> some View {
        let folder = ImageComparisonFileDetails.folder(for: file.path, comparedWith: other, root: root, width: width)
        return VStack(alignment: .leading, spacing: fileSpacing) {
            HStack(spacing: 8) {
                Text(role).font(.system(size: 14, weight: .semibold)).foregroundStyle(ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if let showLocation {
                    Button("Location") { showLocation(file.path, role) }
                        .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
                        .help("Show the full recorded path")
                        .accessibilityLabel("Show recorded location of \(role.lowercased()) file")
                }
            }.frame(height: roleHeight)
            ImageComparisonFileDetails(request: file, role: role, folder: folder, photoDimensions: dimensions)
        }.frame(width: width, alignment: .leading)
    }

    private func read() async {
        guard !Task.isCancelled else { return }
        phase = .reading
        guard available else { return }
        do {
            let pair = try await load(request)
            guard !Task.isCancelled else { return }
            guard pair.count == 2 else { throw DuplicatePreviewError.unverified }
            phase = .ready(reference: pair[0], candidate: pair[1])
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            let retryable: Bool
            switch error {
            case DuplicatePreviewError.changed, DuplicatePreviewError.unverified, DuplicatePreviewError.unsupported,
                 DuplicatePreviewError.tooLarge, DuplicatePreviewError.invalidPage:
                retryable = false
            default: retryable = true
            }
            phase = .failed(error.localizedDescription, retryable: retryable)
        }
    }
}
