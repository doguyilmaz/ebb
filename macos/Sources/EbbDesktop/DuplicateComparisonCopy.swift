import EbbCore
import SwiftUI

struct DuplicateComparisonCopy: View {
    let copy: DuplicateCopy
    let root: String
    let disposition: DuplicateCopyDisposition
    let comparedWith: DuplicateCopy
    let showsFullLocation: Bool
    let compactActions: Bool
    var review: Binding<Bool>?
    var canChangeReview = false
    let reveal: ((String) -> Void)?
    let showDetails: () -> Void
    let keep: () -> Void
    private var kept: Bool { disposition == .keeper }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: compactActions ? 6 : 8) {
                reviewStatus
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                HStack(spacing: compactActions ? 6 : 10) {
                    if !kept {
                        Button("Keep this", action: keep).buttonStyle(.borderless)
                            .font(.system(size: compactActions ? 12 : 13, weight: compactActions ? .medium : .semibold))
                            .foregroundStyle(canChangeReview ? EbbTheme.tide : EbbTheme.muted)
                            .fixedSize().disabled(!canChangeReview)
                            .help("Keep this copy instead. Nothing is removed until you review and confirm.")
                            .accessibilityLabel("Keep previewed copy: \(copy.path)")
                            .accessibilityIdentifier("duplicates.keep-previewed-copy")
                    }
                    Button(action: showDetails) {
                        if compactActions {
                            Image(systemName: "info.circle").frame(width: 20, height: 20)
                        } else {
                            Text("Details")
                        }
                    }
                    .font(EbbTheme.caption).buttonStyle(.borderless).fixedSize()
                    .foregroundStyle(EbbTheme.secondary)
                    .accessibilityLabel(kept ? "Compare details of the kept copy" : "Compare details of the other copy")
                    .accessibilityIdentifier(kept ? "duplicates.details.kept" : "duplicates.details.compared")
                    .help("Compare both locations and modification times")
                    Button { reveal?(copy.path) } label: {
                        Image(systemName: "arrow.up.forward.square").frame(width: 20, height: 20)
                    }
                    .buttonStyle(.borderless).disabled(reveal == nil).help("Show in Finder")
                    .accessibilityLabel("Show \(URL(fileURLWithPath: copy.path).lastPathComponent) in Finder")
                    .accessibilityHint(copy.path)
                }
            }.frame(height: 20)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: DuplicateFileCategory.category(path: copy.path).symbol)
                    .font(.system(size: 20))
                    .foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
                    .frame(width: 24, height: 30)
                    .accessibilityHidden(true)
                DuplicatePreviewCaption(copy: copy, root: root, disposition: disposition, comparedWith: comparedWith)
                    .frame(height: 58)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 70)
            .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if kept {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(EbbTheme.tide.opacity(0.55), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            if showsFullLocation {
                Text(copy.path).font(.system(size: 12, design: .monospaced)).foregroundStyle(EbbTheme.secondary)
                    .textSelection(.enabled).lineLimit(3).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(copy.path).accessibilityLabel("Full path: \(copy.path)")
            }
        }.frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var reviewStatus: some View {
        if let review {
            Toggle("Remove copy", isOn: review)
                .toggleStyle(.checkbox).font(EbbTheme.caption)
                .disabled(!canChangeReview)
                .help("Clear to leave this copy in place. Changes apply to the review draft.")
                .accessibilityLabel("Remove comparison copy: \(copy.path)")
                .accessibilityIdentifier("duplicates.review-previewed-copy")
        } else {
            HStack(spacing: 6) {
                Image(systemName: kept ? "checkmark.circle.fill" : disposition == .skipped ? "minus.circle" : "doc.on.doc")
                    .foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
                    .frame(width: 14, height: 16, alignment: .leading)
                    .accessibilityHidden(true)
                Text(disposition.title)
            }.font(.system(size: 13, weight: .semibold))
                .foregroundStyle(EbbTheme.ink)
                .accessibilityElement(children: .combine)
        }
    }
}
