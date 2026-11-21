import SwiftUI

enum StorageWorkspaceLayout {
    static let inset: CGFloat = 24
    static let headerHeight: CGFloat = 114
    static let footerHeight: CGFloat = 44
    static let bottomInset: CGFloat = 22

    static func inspectorWidth(in panelWidth: CGFloat) -> CGFloat {
        floor(min(420, max(360, (panelWidth + 2 * inset) * 0.34)))
    }

    static func panelHeight(in height: CGFloat) -> CGFloat {
        max(0, height - headerHeight - footerHeight - bottomInset)
    }
}
