public enum DuplicatePreviewResolution: Int, Hashable, Sendable {
    case thumbnail = 768
    case inspection = 2048

    public var maximumPixels: Int { rawValue }
}
