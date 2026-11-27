import SwiftUI

struct NativeInstalledAppIcon: NSViewRepresentable {
    let path: String
    let name: String
    var revision: String? = nil
    var bundleID: String? = nil
    func makeNSView(context: Context) -> AppIconNSView { AppIconNSView() }
    func updateNSView(_ view: AppIconNSView, context: Context) { view.configure(path: path, name: name, revision: revision, bundleID: bundleID) }
    static func dismantleNSView(_ view: AppIconNSView, coordinator: ()) { view.detach() }
}
