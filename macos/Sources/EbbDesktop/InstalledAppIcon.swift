import SwiftUI

struct InstalledAppIcon: View {
    let path: String
    let name: String
    var size: CGFloat = 44
    var revision: String? = nil
    var bundleID: String? = nil
    var cachedOnly = false
    var body: some View { NativeInstalledAppIcon(path: path, name: name, revision: revision, bundleID: bundleID, cachedOnly: cachedOnly).frame(width: size, height: size).accessibilityHidden(true) }
}
