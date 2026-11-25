import AppKit
import Combine
import EbbCore
import QuartzCore
@testable import EbbDesktop

@MainActor
final class DuplicateInteractionFixture: ObservableObject {
    @Published private(set) var reference = false
    @Published private(set) var recordStatus = "Layer export records existing contents; it does not request layout or display."
    let choices = DuplicateChoices()
    weak var contentView: NSView? {
        didSet { if contentView == nil { stopSampling() } }
    }
    private var sequence = 0
    private var revision = 0
    private var transition: [[String: Any]] = []
    private var displayLink: CADisplayLink?
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-duplicate-composition-" + UUID().uuidString)
    private let groups: [DuplicateGroup] = ["Landscape.png", "Report.pdf", "Archive.zip"].map { name in
        DuplicateGroup(size: 4_000_000, copies: ["Originals", "Copies", "Archive"].map { folder in
            DuplicateCopy(path: "/OwnedFixture/" + folder + "/" + name, mtime: 1_700_000_000, bytes: 4_000_000)
        }, wasted: 8_000_000)
    }

    var result: DuplicateResult {
        DuplicateResult(root: "/OwnedFixture", time: "fixture-\(revision)", groups: reference ? [groups[0]] : groups,
                        referencePath: reference ? groups[0].copies[0].path : nil)
    }
    func toggle() {
        stopSampling()
        transition = [windowSample()]
        if #available(macOS 14.0, *), let window = contentView?.window, window.isKeyWindow {
            let link = window.displayLink(target: self, selector: #selector(sampleDisplay(_:)))
            displayLink = link
            link.add(to: .main, forMode: .common)
        }
        revision += 1
        reference.toggle()
        choices.kept.removeAll(); choices.compared.removeAll()
    }

    @objc private func sampleDisplay(_ link: CADisplayLink) {
        var sample = windowSample()
        sample["displayTimestamp"] = link.timestamp
        sample["nextDisplayTimestamp"] = link.targetTimestamp
        transition.append(sample)
        if transition.count >= 9 { stopSampling() }
    }

    private func stopSampling() {
        displayLink?.invalidate()
        displayLink = nil
    }

    private func windowSample() -> [String: Any] {
        let window = contentView?.window
        return [
            "time": CACurrentMediaTime(), "applicationActive": NSApp.isActive,
            "key": window?.isKeyWindow ?? false, "visible": window?.isVisible ?? false,
            "occlusionVisible": window?.occlusionState.contains(.visible) ?? false
        ]
    }

    func activate() {
        NSApp.activate(ignoringOtherApps: true)
        contentView?.window?.makeKeyAndOrderFront(nil)
    }
    func record() {
        guard let view = contentView, let layer = view.layer else { recordStatus = "No backing layer available"; return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            sequence += 1
            let prefix = directory.appendingPathComponent(String(sequence) + (reference ? "-reference" : "-broad"))
            let tree: [String: Any] = [
                "layer": DuplicateLayerRecord.describe(layer),
                "transition": transition,
                "window": ["applicationActive": NSApp.isActive, "key": view.window?.isKeyWindow ?? false,
                           "visible": view.window?.isVisible ?? false,
                           "occlusionVisible": view.window?.occlusionState.contains(.visible) ?? false,
                           "frame": NSStringFromRect(view.window?.frame ?? .zero),
                           "screenVisibleFrame": NSStringFromRect(view.window?.screen?.visibleFrame ?? .zero)]
            ]
            try JSONSerialization.data(withJSONObject: tree, options: [.prettyPrinted, .sortedKeys]).write(to: prefix.appendingPathExtension("json"))
            let width = Int(ceil(layer.bounds.width * 2)), height = Int(ceil(layer.bounds.height * 2))
            guard width > 0, height > 0, width <= 4096, height <= 4096,
                  let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                recordStatus = "Unsupported layer size"; return
            }
            context.scaleBy(x: 2, y: 2)
            if layer.isGeometryFlipped {
                context.translateBy(x: 0, y: layer.bounds.height)
                context.scaleBy(x: 1, y: -1)
            }
            context.translateBy(x: -layer.bounds.minX, y: -layer.bounds.minY)
            layer.render(in: context)
            guard let image = context.makeImage(), let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
            try png.write(to: prefix.appendingPathExtension("png"))
            recordStatus = "Saved layer composition \(sequence) · \(prefix.path)"
        } catch { recordStatus = error.localizedDescription }
    }
}
