import AppKit
import EbbRuntime

enum DuplicatePreviewPhase {
    case idle, loading, ready(NSImage, String)
    case failed(String, retry: DuplicatePreviewRequest?)
}
