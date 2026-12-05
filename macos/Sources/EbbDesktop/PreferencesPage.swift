import SwiftUI

enum PreferencesPage: String, CaseIterable, Identifiable {
    case general, scanning, protection, connections
    var id: Self { self }
    var title: String {
        switch self { case .general: "General"; case .scanning: "Scanning"; case .protection: "Protection"; case .connections: "Connections" }
    }
    var subtitle: String {
        switch self {
        case .general: "Set appearance, menu bar access and low-space reminders."
        case .scanning: "Choose where to look and what to highlight."
        case .protection: "Keep important folders out of cleanup plans."
        case .connections: "Background activity, connected disks and web access."
        }
    }
}
