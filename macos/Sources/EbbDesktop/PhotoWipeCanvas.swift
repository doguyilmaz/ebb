import AppKit
import SwiftUI

struct PhotoWipeCanvas: NSViewRepresentable {
    let reference: CGImage
    let candidate: CGImage
    @Binding var fraction: Double

    func makeNSView(context: Context) -> PhotoWipeCanvasView { PhotoWipeCanvasView(frame: .zero) }

    func updateNSView(_ view: PhotoWipeCanvasView, context: Context) {
        view.configure(reference: reference, candidate: candidate)
        view.setDivider(fraction)
        view.onMove = { fraction = $0 }
    }

    static func dismantleNSView(_ view: PhotoWipeCanvasView, coordinator: ()) {
        view.onMove = nil
        view.clear()
    }
}

final class PhotoWipeCanvasView: NSView {
    private let referenceImage = CALayer()
    private let candidateImage = CALayer()
    private let candidateClip = CALayer()
    private let divider = CALayer()
    private let grip = CALayer()
    private var displayedReference: CGImage?
    private var displayedCandidate: CGImage?
    private(set) var fraction = 0.5
    var onMove: ((Double) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for image in [referenceImage, candidateImage] {
            image.contentsGravity = .resizeAspect
        }
        layer?.addSublayer(referenceImage)
        layer?.addSublayer(candidateClip)
        layer?.addSublayer(divider)
        candidateClip.addSublayer(candidateImage)
        candidateClip.masksToBounds = true
        divider.backgroundColor = NSColor.white.cgColor
        divider.shadowColor = NSColor.black.cgColor
        divider.shadowOpacity = 0.8
        divider.shadowOffset = .zero
        divider.shadowRadius = 2
        grip.bounds = CGRect(x: 0, y: 0, width: 28, height: 22)
        grip.cornerRadius = 11
        grip.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
        grip.borderColor = NSColor.white.cgColor
        grip.borderWidth = 1
        let chevrons = CAShapeLayer()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 11, y: 8))
        path.addLine(to: CGPoint(x: 8, y: 11))
        path.addLine(to: CGPoint(x: 11, y: 14))
        path.move(to: CGPoint(x: 17, y: 8))
        path.addLine(to: CGPoint(x: 20, y: 11))
        path.addLine(to: CGPoint(x: 17, y: 14))
        chevrons.frame = grip.bounds
        chevrons.path = path
        chevrons.fillColor = nil
        chevrons.strokeColor = NSColor.white.cgColor
        chevrons.lineWidth = 1.5
        chevrons.lineCap = .round
        chevrons.lineJoin = .round
        grip.addSublayer(chevrons)
        divider.addSublayer(grip)
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(reference: CGImage, candidate: CGImage) {
        guard displayedReference !== reference || displayedCandidate !== candidate else { return }
        displayedReference = reference
        displayedCandidate = candidate
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        referenceImage.contents = reference
        candidateImage.contents = candidate
        CATransaction.commit()
    }

    func clear() {
        displayedReference = nil
        displayedCandidate = nil
        referenceImage.contents = nil
        candidateImage.contents = nil
    }

    func setDivider(_ value: Double) {
        guard value.isFinite else { return }
        let clamped = min(1, max(0, value))
        guard fraction != clamped else { return }
        fraction = clamped
        placeLayers()
    }

    override func layout() {
        super.layout()
        placeLayers()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func mouseDown(with event: NSEvent) { moveDivider(with: event) }
    override func mouseDragged(with event: NSEvent) { moveDivider(with: event) }

    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let background = EbbTheme.nativePaper.cgColor
            layer?.backgroundColor = background
            // Both sides composite onto paper. Transparent candidate pixels
            // must not reveal pixels from the reference behind them.
            candidateClip.backgroundColor = background
        }
    }

    private func placeLayers() {
        let width = bounds.width, height = bounds.height, cut = width * fraction
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        referenceImage.frame = CGRect(x: 0, y: 0, width: width, height: height)
        candidateClip.frame = CGRect(x: cut, y: 0, width: max(0, width - cut), height: height)
        candidateImage.frame = CGRect(x: -cut, y: 0, width: width, height: height)
        divider.frame = CGRect(x: cut - 1, y: 0, width: 2, height: height)
        grip.position = CGPoint(x: 1, y: height / 2)
        divider.isHidden = fraction == 0 || fraction == 1
        CATransaction.commit()
    }

    private func moveDivider(with event: NSEvent) {
        guard bounds.width > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        setDivider((point.x - bounds.minX) / bounds.width)
        onMove?(fraction)
    }
}
