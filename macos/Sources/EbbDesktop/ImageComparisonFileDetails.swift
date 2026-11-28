import AppKit
import EbbRuntime
import SwiftUI

struct ImageComparisonFileDetails: View {
    static let photoHeight: CGFloat = 72
    let request: DuplicatePreviewRequest
    let role: String
    let folder: String
    var photoDimensions: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: request.isPDF ? 5 : 4) {
            Text((request.path as NSString).lastPathComponent)
                .font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
            Text(folder).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .lineLimit(1).truncationMode(.middle)
                .accessibilityLabel((request.path as NSString).deletingLastPathComponent)
            HStack {
                Text(DiskFormat.bytes(request.logicalBytes)).monospacedDigit()
                Spacer(minLength: 8)
                Text(DiskFormat.fileDate(request.modified)).lineLimit(1)
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            if !request.isPDF {
                HStack {
                    Text("Image dimensions").foregroundStyle(EbbTheme.secondary)
                    Spacer(minLength: 8)
                    Text(photoDimensions.map { $0 + " px" } ?? "—").monospacedDigit().lineLimit(1)
                        .foregroundStyle(photoDimensions == nil ? EbbTheme.secondary : EbbTheme.ink)
                }.font(EbbTheme.caption)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(photoDimensions.map { "Image dimensions, \($0) pixels" } ?? "Image dimensions unavailable")
            }
        }
        .help(request.path)
        .accessibilityElement(children: .contain).accessibilityLabel(role + " file details")
    }

    static func folder(for path: String, comparedWith other: String?, root: String, width: CGFloat) -> String {
        if let other, let distinct = DiskFormat.comparisonFolder(for: path, comparedWith: other) {
            let summaryWidth = (distinct.summary as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width
            return ceil(summaryWidth) <= width ? distinct.summary : distinct.branch
        }
        return DiskFormat.parentLocation(path, relativeTo: root)
    }
}
