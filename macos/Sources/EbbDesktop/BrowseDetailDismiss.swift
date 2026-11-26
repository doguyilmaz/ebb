import SwiftUI

private struct BrowseDetailDismiss: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

extension EnvironmentValues {
    var browseDetailDismiss: (@MainActor () -> Void)? {
        get { self[BrowseDetailDismiss.self] }
        set { self[BrowseDetailDismiss.self] = newValue }
    }
}
