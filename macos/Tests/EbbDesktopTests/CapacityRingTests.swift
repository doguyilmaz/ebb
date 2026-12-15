import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class CapacityRingTests: XCTestCase {
    func testFreeArcMatchesAvailableBytesEvenOnNearlyFullDisks() throws {
        let capacity: UInt64 = 500_000_000_000
        for diameter: CGFloat in [184, 260] {
            for dark in [false, true] {
                for free: UInt64 in [0, 2_500_000_000, 9_130_000_000, 125_000_000_000, capacity] {
                    let ring = CapacityRingView(used: capacity - free, free: free, capacity: capacity, diameter: diameter)
                        .background(EbbTheme.panel)
                        .environment(\.colorScheme, dark ? .dark : .light)
                    let (host, window) = AppLibraryFixture.mount(ring, size: CGSize(width: diameter, height: diameter),
                        appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                    defer { window.contentView = nil }
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    XCTAssertEqual(try trackShare(bitmap, diameter: diameter), Double(free) / Double(capacity),
                        accuracy: 0.003, "diameter \(diameter), dark \(dark), free \(free)")
                }
            }
        }
    }

    // Sample the neutral track along its centerline so rounded caps cannot hide a short free arc.
    private func trackShare(_ bitmap: NSBitmapImageRep, diameter: CGFloat) throws -> Double {
        let samples = 1440
        let center = CGFloat(bitmap.pixelsWide) / 2
        let radius = (diameter / 2 - 10) * CGFloat(bitmap.pixelsWide) / diameter
        var neutral = 0
        for index in 0..<samples {
            let angle = (Double(index) + 0.5) * 2 * .pi / Double(samples)
            let x = Int(center + radius * cos(angle))
            let y = Int(center + radius * sin(angle))
            let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            if pixel.greenComponent - pixel.redComponent < 0.18 { neutral += 1 }
        }
        return Double(neutral) / Double(samples)
    }
}
