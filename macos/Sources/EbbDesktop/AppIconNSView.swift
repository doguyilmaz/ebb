import AppKit

final class AppIconNSView: NSView {
    let image = NSImageView()
    private let initial = NSTextField(labelWithString: "")
    private let read: @Sendable (AppIconRequest) async -> CGImage?
    private let cache: AppIconImageCache
    private var request = UUID()
    private var cachedOnly = false
    private var initialPointSize: CGFloat = 0
    private(set) var task: Task<Void, Never>?
    private(set) var representedSource: AppIconRequest?
    var representedPath: String? { representedSource?.path }
    private(set) var isDetached = false

    convenience init() { self.init(read: AppIconLoader.load, cache: .shared) }
    init(read: @escaping @Sendable (AppIconRequest) async -> CGImage?, cache: AppIconImageCache = AppIconImageCache()) {
        self.read = read
        self.cache = cache
        super.init(frame: .zero)
        image.imageScaling = .scaleProportionallyUpOrDown
        initial.alignment = .center; initial.textColor = EbbTheme.nativeTide
        for view in [image, initial] { view.setAccessibilityElement(false); addSubview(view) }
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    deinit { task?.cancel() }

    func configure(path: String, name: String, revision: String? = nil, bundleID: String? = nil, cachedOnly: Bool = false) {
        guard !isDetached else { return }
        let letter = String(name.prefix(1))
        if initial.stringValue != letter { initial.stringValue = letter }
        let source = AppIconRequest(path: path, revision: revision, bundleID: bundleID)
        guard representedSource != source || self.cachedOnly != cachedOnly else { return }
        self.cachedOnly = cachedOnly
        representedSource = source; request = UUID()
        task?.cancel(); task = nil
        if let cached = cache.image(for: source) {
            image.image = cached; initial.isHidden = true; needsDisplay = true
            return
        }
        image.image = nil; initial.isHidden = false
        needsDisplay = true
        guard !cachedOnly else { return }
        let token = request; let reader = read
        task = Task { [weak self] in
            let bitmap = await reader(source)
            guard !Task.isCancelled, let self, !self.isDetached, self.request == token else { return }
            // A second visible cell may already have wrapped this bitmap.
            if let cached = self.cache.image(for: source) { self.image.image = cached }
            else if let bitmap {
                let icon = NSImage(cgImage: bitmap, size: .zero)
                self.cache.insert(icon, for: source)
                self.image.image = icon
            } else {
                self.image.image = nil
            }
            self.initial.isHidden = self.image.image != nil
            self.needsDisplay = true; self.task = nil
        }
    }
    override func layout() {
        super.layout()
        image.frame = bounds
        let pointSize = max(14, min(22, bounds.width * 0.4))
        if initialPointSize != pointSize {
            initialPointSize = pointSize
            initial.font = .systemFont(ofSize: pointSize, weight: .semibold)
        }
        initial.frame = CGRect(x: 0, y: (bounds.height - 25) / 2, width: bounds.width, height: 25)
    }
    override func draw(_ dirtyRect: NSRect) {
        guard image.image == nil else { return }
        EbbTheme.nativeTide.withAlphaComponent(0.1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
    }
    func detach() {
        guard !isDetached else { return }
        clear(); isDetached = true
    }
    func clear() {
        request = UUID(); task?.cancel(); task = nil
        representedSource = nil; image.image = nil; initial.stringValue = ""
    }
}
