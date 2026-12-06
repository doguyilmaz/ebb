import EbbRuntime
import SwiftUI

extension SystemActivityMemoryPressure {
    var title: String {
        switch self { case .normal: "Normal pressure"; case .warning: "Elevated pressure"; case .critical: "High pressure" }
    }
    var explanation: String {
        switch self {
        case .normal: "macOS has enough memory for the current workload."
        case .warning: "macOS is working harder to keep memory available."
        case .critical: "Memory demand is high. Apps may respond more slowly."
        }
    }
    var color: Color {
        switch self { case .normal: EbbTheme.tide; case .warning: EbbTheme.orange; case .critical: EbbTheme.rose }
    }
}
