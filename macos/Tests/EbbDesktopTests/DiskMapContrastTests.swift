import AppKit
import Testing
@testable import EbbDesktop

@MainActor
struct DiskMapContrastTests {
    @Test func mapLabelsHaveReadableContrastAgainstTheirCompositedFillInBothAppearances() throws {
        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try #require(NSAppearance(named: appearanceName))
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.appearance = appearance
            for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
                for age in [false, true] {
                    view.configure(try DiskMapRefinementFixture.configuration(mode: mode, age: age)); view.layoutSubtreeIfNeeded()
                    var backdrop = NSColor.clear
                    appearance.performAsCurrentDrawingAppearance { backdrop = EbbTheme.nativePaper.usingColorSpace(.sRGB) ?? .clear }
                    for (index, region) in view.regions.enumerated() {
                        let layer = view.regionLayers[index]
                        let fill = try #require(layer.fillColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB))
                        let ink = try #require(layer.nameText.foregroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB))
                        let alpha = fill.alphaComponent
                        let displayed = NSColor(srgbRed: fill.redComponent * alpha + backdrop.redComponent * (1 - alpha), green: fill.greenComponent * alpha + backdrop.greenComponent * (1 - alpha), blue: fill.blueComponent * alpha + backdrop.blueComponent * (1 - alpha), alpha: 1)
                        let values = [luminance(displayed), luminance(ink)].sorted()
                        let ratio = (values[1] + 0.05) / (values[0] + 0.05)
                        print("DISK_MAP_CONTRAST \(mode.rawValue) age=\(age) \(appearanceName.rawValue) \(region.part.node.kind) ratio=\(ratio)")
                        #expect(ratio >= 4.5, "\(region.part.node.mapTitle) in \(appearanceName.rawValue) needs readable label contrast")
                    }
                }
            }
        }
    }

    private func luminance(_ color: NSColor) -> CGFloat {
        func linear(_ component: CGFloat) -> CGFloat { component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }
}
