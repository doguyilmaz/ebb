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
    let load: (PhotoWipeRequest) async throws -> [DuplicatePreview]

    private struct LoadID: Equatable {
        let available: Bool
        let retry: Int
    }

    private enum Phase {
        case reading
        case ready(reference: CGImage, candidate: CGImage)
        case failed(String, retryable: Bool)
    }

    @State private var phase: Phase = .reading
    @State private var fraction = 0.5
    @State private var retry = 0

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                file(request.reference.path, role: "Reference", ink: EbbTheme.tide, alignment: .leading)
                file(request.candidate.path, role: "Comparison", ink: EbbTheme.ink, alignment: .trailing)
            }.frame(height: 44)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 12) {
                Text("Divider").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                Slider(value: $fraction, in: 0...1).labelsHidden().tint(EbbTheme.tide)
                    .accessibilityLabel("Photo comparison divider")
                    .accessibilityValue(fraction.formatted(.percent))
                    .disabled(!canMove)
                Text(fraction.formatted(.percent)).font(EbbTheme.caption).monospacedDigit()
                    .foregroundStyle(EbbTheme.secondary).frame(width: 52, alignment: .trailing)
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
                PhotoWipeCanvas(reference: reference, candidate: candidate, fraction: $fraction)
                    .accessibilityHidden(true)
            case .failed(let message, let retryable):
                VStack(spacing: 12) {
                    Text(message).multilineTextAlignment(.center).foregroundStyle(EbbTheme.secondary)
                    if retryable { Button("Try again") { retry &+= 1 } }
                }.padding(18)
            }
        }
    }

    private func file(_ path: String, role: String, ink: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(role).font(EbbTheme.caption.weight(.semibold)).foregroundStyle(ink)
            Text((path as NSString).lastPathComponent).font(EbbTheme.body)
                .lineLimit(1).truncationMode(.middle).help(path)
        }.frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
            .accessibilityElement(children: .ignore).accessibilityLabel(role + " photo, " + path)
    }

    private func read() async {
        guard !Task.isCancelled else { return }
        phase = .reading
        guard available else { return }
        do {
            let pair = try await load(request)
            guard !Task.isCancelled else { return }
            guard pair.count == 2 else { throw DuplicatePreviewError.unverified }
            phase = .ready(reference: pair[0].image, candidate: pair[1].image)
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
