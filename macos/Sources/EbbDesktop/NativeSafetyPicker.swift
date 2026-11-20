import AppKit
import SwiftUI

struct NativeSafetyPicker: NSViewRepresentable {
    static let values = ["all", "regenerable", "caution", "user-data"]
    static let titles = ["All files", "App-generated", "Review first", "Personal files"]
    static let tooltips = [
        "Show every cleanup item from this scan.",
        "Caches, logs and build files that apps recreate automatically.",
        "Installers, old projects or downloads you may still want to keep.",
        "Documents, media and other files you created or saved."
    ]
    @Binding var selection: String
    @Environment(\.colorScheme) private var colorScheme

    func makeCoordinator() -> NativeSafetyPickerCoordinator { NativeSafetyPickerCoordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: Self.titles, trackingMode: .selectOne, target: context.coordinator, action: #selector(NativeSafetyPickerCoordinator.choose(_:)))
        control.segmentDistribution = .fillEqually
        control.font = .systemFont(ofSize: 14)
        for (index, tip) in Self.tooltips.enumerated() { control.setToolTip(tip, forSegment: index) }
        control.setAccessibilityLabel("Cleanup file groups")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.selectedSegmentBezelColor = EbbTheme.resolved(EbbTheme.nativeTideFill, dark: colorScheme == .dark)
        let index = Self.values.firstIndex(of: selection) ?? -1
        if control.selectedSegment != index { control.selectedSegment = index }
    }

    static func dismantleNSView(_ control: NSSegmentedControl, coordinator: NativeSafetyPickerCoordinator) {
        control.target = nil
        control.action = nil
        coordinator.detach()
    }
}
