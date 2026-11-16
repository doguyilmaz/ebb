import AppKit

enum DuplicatePreviewPhase {
    case idle, loading, ready(NSImage, String), failed(String)
}
