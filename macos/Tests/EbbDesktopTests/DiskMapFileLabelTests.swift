import AppKit
import Testing
@testable import EbbDesktop

@MainActor
struct DiskMapFileLabelTests {
    @Test func compactLabelsKeepTheSequenceAndExtension() {
        let font = NSFont.systemFont(ofSize: 14, weight: .medium)
        var labels = DiskMapFileLabels()
        for width in [65.0, 75, 89, 128] {
            let first = labels.label("Frame-02.mov", width: width, font: font)
            let second = labels.label("Frame-03.mov", width: width, font: font)
            #expect(first.hasSuffix("02.mov"))
            #expect(second.hasSuffix("03.mov"))
            #expect(first != second)
            #expect((first as NSString).size(withAttributes: [.font: font]).width <= width)
            #expect((second as NSString).size(withAttributes: [.font: font]).width <= width)
        }
        #expect(labels.label("Frame-02.mov", width: 180, font: font) == "Frame-02.mov")
    }

    @Test func longNamesAndExtensionsFitWithoutReplacingGraphemes() {
        let font = NSFont.systemFont(ofSize: 14, weight: .medium)
        var labels = DiskMapFileLabels()
        let first = labels.label("Alpha signed contract.pdf", width: 98, font: font)
        let second = labels.label("Beta signed contract.pdf", width: 98, font: font)
        #expect(first.hasPrefix("A") && first.hasSuffix(".pdf"))
        #expect(second.hasPrefix("B") && second.hasSuffix(".pdf"))
        #expect(first != second)
        let inputs = [
            "納品アーカイブ — résumé-02.mov",
            "👩🏽‍💻 Workshop-02.mediacatalogbackup",
            ".workspace-draft-02",
            "Kite.abcdefghijklmnopqrstuvwxyz",
        ]
        for input in inputs {
            let label = labels.label(input, width: 68, font: font)
            #expect(label.contains("…"))
            #expect(!label.contains("�"))
            #expect((label as NSString).size(withAttributes: [.font: font]).width <= 68)
        }
        #expect(labels.label(inputs[1], width: 68, font: font).hasSuffix("02"))
        #expect(labels.label(inputs[2], width: 68, font: font).hasSuffix("02"))
    }

    @Test func compactMapActionsAndReadoutUseTheFullPath() throws {
        for mode in [ExplorerMode.treemap, .icicle] {
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 680, height: 500))
            defer { view.detach() }
            view.configure(try DiskMapRefinementFixture.configuration(mode: mode))
            view.layoutSubtreeIfNeeded()
            let path = "/SampleDisk/Work/report.bin"
            let index = try #require(view.regions.firstIndex { $0.part.path == path })
            let elements = try #require(view.accessibilityChildren()).compactMap { $0 as? DiskMapAccessibilityElement }
            let element = elements[index]
            #expect(element.accessibilityLabel()?.contains("report.bin") == true)
            #expect(element.accessibilityHelp() == path)
            view.highlight(index, animated: false, controlsCursor: false)
            #expect(view.toolTip?.hasSuffix("\n" + path) == true)
            var inspected: String?
            view.inspect = { inspected = $0 }
            view.perform(.init(generation: view.generation, item: view.regions[index].part.hoverItem), keyboard: false)
            #expect(inspected == path)
        }
    }
}
