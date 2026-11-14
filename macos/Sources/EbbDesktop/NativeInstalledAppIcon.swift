import SwiftUI

struct NativeInstalledAppIcon: NSViewRepresentable {
    let path: String
    let name: String
    func makeNSView(context: Context) -> AppIconNSView { AppIconNSView() }
    func updateNSView(_ view: AppIconNSView, context: Context) { view.configure(path: path, name: name) }
    static func dismantleNSView(_ view: AppIconNSView, coordinator: ()) { view.detach() }
}
