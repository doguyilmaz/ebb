import SwiftUI

enum SystemActivityMetric: String, CaseIterable, Identifiable {
    case cpu, memory, disk, network
    var id: Self { self }
    var title: String {
        switch self { case .cpu: "CPU"; case .memory: "Memory"; case .disk: "Disk activity"; case .network: "Network" }
    }
    var symbol: String {
        switch self { case .cpu: "cpu"; case .memory: "memorychip"; case .disk: "internaldrive"; case .network: "network" }
    }
    var color: Color {
        switch self { case .cpu: EbbTheme.palette[0]; case .memory: EbbTheme.palette[2]; case .disk: EbbTheme.tide; case .network: EbbTheme.palette[4] }
    }
    var secondaryColor: Color { self == .disk ? EbbTheme.palette[2] : EbbTheme.palette[0] }
    func upperBound(_ points: [SystemActivityPoint]) -> Double {
        if self == .cpu || self == .memory { return 1 }
        return max(1, points.reduce(0) { maximum, point in
            let pair = values(point)
            return max(maximum, pair.0 ?? 0, pair.1 ?? 0)
        } * 1.1)
    }
    func values(_ point: SystemActivityPoint) -> (Double?, Double?) {
        switch self {
        case .cpu: (point.cpu, nil)
        case .memory: (point.memory, nil)
        case .disk: (point.diskRead, point.diskWrite)
        case .network: (point.download, point.upload)
        }
    }
}
