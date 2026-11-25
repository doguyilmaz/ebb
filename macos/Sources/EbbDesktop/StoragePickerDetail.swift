import SwiftUI

struct StoragePickerDetail: View {
    let source: StoragePickerSource?
    var disconnected = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let source {
                Text(source.name).font(EbbTheme.title).lineLimit(2)
                    .frame(minHeight: 52, alignment: .topLeading).help(source.name)
                Text(source.path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(source.path)
                    .frame(height: 36, alignment: .topLeading)
                Text(disconnected ? "Disconnected" : source.summary).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(disconnected ? EbbTheme.orange : EbbTheme.tide)
                    .frame(height: 20, alignment: .leading)
                Text(disconnected ? "The disk was disconnected before scanning. Reconnect it or choose another location." : source.explanation)
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(source.provenance ?? "Review cleanup suggestions separately after the scan.")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(3)
            } else {
                Image(systemName: "externaldrive.badge.magnifyingglass").font(.system(size: 34, weight: .light)).foregroundStyle(EbbTheme.tide)
                    .padding(.top, 30)
                Text("Where should we look?").font(EbbTheme.title)
                Text("Choose a disk or folder to see its details. For another location, use Choose folder.")
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                Spacer(minLength: 0)
                Text("You stay in control of what gets scanned.").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
