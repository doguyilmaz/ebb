import SwiftUI

struct InstalledAppIcon: View {
    let path: String
    let name: String
    var size: CGFloat = 44
    var body: some View { NativeInstalledAppIcon(path: path, name: name).frame(width: size, height: size).accessibilityHidden(true) }
}
