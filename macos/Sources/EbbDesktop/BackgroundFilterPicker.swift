import AppKit
import SwiftUI

struct BackgroundFilterPicker: NSViewRepresentable {
    @Binding var selection: BackgroundItemFilter
    @Environment(\.colorScheme) private var colorScheme
    func makeCoordinator() -> BackgroundFilterPickerCoordinator { BackgroundFilterPickerCoordinator(selection: $selection) }
    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: BackgroundItemFilter.allCases.map(\.title), trackingMode: .selectOne, target: context.coordinator, action: #selector(BackgroundFilterPickerCoordinator.choose(_:)))
        control.font = .systemFont(ofSize: 14)
        control.segmentDistribution = .fillEqually
        control.setAccessibilityLabel("Background helper groups")
        return control
    }
    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.selectedSegmentBezelColor = EbbTheme.resolved(EbbTheme.nativeTideFill, dark: colorScheme == .dark)
        control.selectedSegment = BackgroundItemFilter.allCases.firstIndex(of: selection) ?? 0
    }
    static func dismantleNSView(_ control: NSSegmentedControl, coordinator: BackgroundFilterPickerCoordinator) {
        control.target = nil
        control.action = nil
        coordinator.selection = .constant(.all)
    }
}
