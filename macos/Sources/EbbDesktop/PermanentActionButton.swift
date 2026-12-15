import AppKit
import SwiftUI

struct PermanentActionButton: View {
    let title: String
    let enabled: Bool
    let confirm: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var phase = HoldControl.Phase.idle

    var body: some View {
        HStack(spacing: 4) {
            ZStack {
                Text("Hold").opacity(phase == .ready ? 0 : 1)
                Image(systemName: "checkmark").opacity(phase == .ready ? 1 : 0)
            }
            Text("·")
            Text(title)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(enabled ? Color.white : Color(nsColor: .secondaryLabelColor))
        .padding(.horizontal, 9).frame(height: 24).fixedSize()
        .background {
            let surface = RoundedRectangle(cornerRadius: 6, style: .continuous)
            surface.fill(enabled ? EbbTheme.danger : Color(nsColor: .quaternaryLabelColor))
                .overlay {
                    if enabled {
                        GeometryReader { geometry in
                            let width = geometry.size.width
                            let amount = phase == .idle || (reduced && phase != .ready) ? CGFloat.zero : width
                            ZStack(alignment: .trailing) {
                                Color.black.opacity(0.3)
                                if !opaque && !reduced {
                                    LinearGradient(colors: [.clear, .white.opacity(0.23)], startPoint: .leading, endPoint: .trailing)
                                        .frame(width: 20)
                                }
                            }
                            .frame(width: width)
                            .offset(x: amount - width)
                            .animation(reduced ? nil : phase == .holding ? .linear(duration: HoldControl.duration) : .easeOut(duration: 0.14), value: amount)
                            if !opaque {
                                LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.12)], startPoint: .top, endPoint: .bottom)
                            }
                        }.clipShape(surface)
                    }
                }
                .overlay { surface.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.7) }
        }
        .accessibilityHidden(true)
        .overlay {
            HoldInput(title: title, enabled: enabled, phase: $phase, confirm: confirm)
        }
        .help("Hold for one second and release here to confirm. Drag away to cancel. With keyboard focus, press Space.")
    }
}

private struct HoldInput: NSViewRepresentable {
    let title: String
    let enabled: Bool
    @Binding var phase: HoldControl.Phase
    let confirm: () -> Void

    func makeNSView(context: Context) -> HoldControl { HoldControl(frame: .zero) }
    func updateNSView(_ view: HoldControl, context: Context) {
        view.setAccessibilityLabel(title)
        view.setAccessibilityHelp("Activate to confirm this permanent action.")
        view.confirm = confirm
        view.change = { phase = $0 }
        view.isEnabled = enabled
        if !enabled && view.phase != .idle {
            view.cancelHold(notify: false)
            DispatchQueue.main.async { [weak view] in
                if let view, view.phase == .idle { view.change?(.idle) }
            }
        }
    }
    static func dismantleNSView(_ view: HoldControl, coordinator: ()) {
        view.cancelHold(notify: false)
        view.change = nil
        view.confirm = nil
    }
}

final class HoldControl: NSButton {
    enum Phase { case idle, holding, ready }
    static let duration: TimeInterval = 1
    private(set) var phase = Phase.idle
    private var start: TimeInterval?
    private var timer: Task<Void, Never>?
    var change: ((Phase) -> Void)?
    var confirm: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        title = ""
        isBordered = false
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(activate)
        focusRingType = .exterior
    }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { .init(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }
    override func draw(_ dirtyRect: NSRect) {}
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill() }
    override var focusRingMaskBounds: NSRect { bounds }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
        cancelHold()
        super.viewWillMove(toWindow: newWindow)
        if let newWindow {
            NotificationCenter.default.addObserver(self, selector: #selector(lostFocus), name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    @objc private func lostFocus() { cancelHold() }
    @objc private func activate() {
        guard isEnabled, phase == .idle else { return }
        confirm?()
    }
    override func mouseDown(with event: NSEvent) {
        guard isEnabled, window?.isKeyWindow == true, phase == .idle, event.clickCount == 1 else { return }
        begin(at: event.timestamp)
    }
    func begin(at time: TimeInterval) {
        guard phase == .idle, isEnabled else { return }
        start = time
        phase = .holding
        change?(.holding)
        timer = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(Self.duration * 1_000_000_000)) }
            catch { return }
            guard let self, self.isEnabled, self.phase == .holding else { return }
            self.phase = .ready
            self.change?(.ready)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        if !bounds.contains(convert(event.locationInWindow, from: nil)) { cancelHold() }
    }
    override func mouseUp(with event: NSEvent) {
        finish(at: event.timestamp, inside: window?.isKeyWindow == true && bounds.contains(convert(event.locationInWindow, from: nil)))
    }
    func finish(at time: TimeInterval, inside: Bool) {
        let ready = inside && isEnabled && phase == .ready && start.map { time - $0 >= Self.duration } == true
        cancelHold()
        if ready { confirm?() }
    }
    override func cancelOperation(_ sender: Any?) {
        if phase != .idle { cancelHold() } else { super.cancelOperation(sender) }
    }
    func cancelHold(notify: Bool = true) {
        timer?.cancel()
        timer = nil
        start = nil
        guard phase != .idle else { return }
        phase = .idle
        if notify { change?(.idle) }
    }
}
