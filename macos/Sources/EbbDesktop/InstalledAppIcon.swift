import AppKit
import SwiftUI

struct InstalledAppIcon: View {
    let path: String
    let name: String
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().interpolation(.high) }
            else { Text(String(name.prefix(1))).font(.system(size: 18, weight: .semibold)).foregroundStyle(EbbTheme.blue).frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 9)) }
        }.frame(width: 38, height: 38).accessibilityHidden(true)
            .task(id: path) {
                let data = await AppIconLoader.shared.data(for: path)
                guard !Task.isCancelled else { return }
                image = data.flatMap(NSImage.init(data:))
            }
    }
}
