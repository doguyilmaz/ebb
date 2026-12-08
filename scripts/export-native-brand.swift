import AppKit

/// Exports the same native vector artwork used by the menu bar.
@main
struct ExportNativeBrand {
    @MainActor static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "assets/brand/native-marks", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, bands, mono) in [("ebb-mark-color", true, false), ("ebb-mark-template", true, true), ("ebb-crescent-template", false, true)] {
            let image = EbbBrandMark.image(size: 256, bands: bands, monochrome: mono)
            image.isTemplate = false
            let view = NSImageView(frame: NSRect(x: 0, y: 0, width: 256, height: 256))
            view.image = image
            try view.dataWithPDF(inside: view.bounds).write(to: directory.appendingPathComponent(name + ".pdf"))
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            bitmap.size = NSSize(width: 256, height: 256)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            image.draw(in: view.bounds)
            NSGraphicsContext.restoreGraphicsState()
            try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name + ".png"))
        }
    }
}
