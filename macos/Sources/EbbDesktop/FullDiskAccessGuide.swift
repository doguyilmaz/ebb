import EbbCore
import Foundation

struct FullDiskAccessGuide {
    let target: String
    let path: String?
    let instruction: String

    init(access: Access?) {
        let location = access?.path.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0).standardizedFileURL : nil }
        if access?.kind == "app", let location {
            target = location.deletingPathExtension().lastPathComponent
            path = location.path
            instruction = "Add \(target) in Full Disk Access and turn it on. Quit and reopen ebb, then scan again."
            return
        }
        if access?.kind == "terminal" {
            let name = access?.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            target = name.isEmpty ? "The terminal that started ebb" : name
            path = nil
            instruction = "Turn on access for \(target). Restart that terminal and ebb, then scan again."
            return
        }
        if access?.kind == "binary", let location {
            target = location.lastPathComponent + " command"
            path = location.path
            instruction = "Add the command shown below in Full Disk Access and turn it on. Restart ebb, then scan again."
            return
        }
        target = "The app that started ebb"
        path = nil
        instruction = "Allow the app or terminal that starts ebb in Full Disk Access. Reopen it, then scan again."
    }
}
