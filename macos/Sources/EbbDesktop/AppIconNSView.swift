import AppKit

final class AppIconNSView: NSView {
    let image = NSImageView()
    private let initial = NSTextField(labelWithString: "")
    private let read: @Sendable (String) async -> Data?
    private var request = UUID()
    private(set) var task: Task<Void, Never>?
    private(set) var representedPath: String?
    private(set) var isDetached = false

    init(read: @escaping @Sendable (String) async -> Data? = AppIconLoader.load) {
        self.read = read
        super.init(frame: .zero)
        image.imageScaling = .scaleProportionallyUpOrDown
        initial.alignment = .center; initial.textColor = .systemBlue
        for view in [image, initial] { view.setAccessibilityElement(false); addSubview(view) }
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    deinit { task?.cancel() }

    func configure(path: String, name: String) {
        guard !isDetached else { return }
        initial.stringValue = String(name.prefix(1))
        guard representedPath != path else { return }
        representedPath = path; request = UUID()
        task?.cancel(); image.image = nil; initial.isHidden = false; needsDisplay = true
        let token = request; let reader = read
        task = Task { [weak self] in
            let data = await reader(path)
            guard !Task.isCancelled, let self, !self.isDetached, self.request == token else { return }
            self.image.image = data.flatMap(NSImage.init(data:))
            self.initial.isHidden = self.image.image != nil
            self.needsDisplay = true; self.task = nil
        }
    }
    override func layout() {
        super.layout()
        image.frame = bounds
        initial.font = .systemFont(ofSize: max(14, min(22, bounds.width * 0.4)), weight: .semibold)
        initial.frame = CGRect(x: 0, y: (bounds.height - 25) / 2, width: bounds.width, height: 25)
    }
    override func draw(_ dirtyRect: NSRect) {
        guard image.image == nil else { return }
        NSColor.systemBlue.withAlphaComponent(0.1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
    }
    func detach() {
        guard !isDetached else { return }
        clear(); isDetached = true
    }
    func clear() {
        request = UUID(); task?.cancel(); task = nil
        representedPath = nil; image.image = nil; initial.stringValue = ""
    }
}
