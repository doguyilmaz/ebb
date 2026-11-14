import Foundation

public enum BrewError: LocalizedError, Sendable {
    case unavailable, demo, busy, root, processUnavailable, timedOut, outputLimit, invalidInventory, staleReview, unsupportedPackage
    case processFailed(Int32), commandFailed(Int32, String), configuration(String), followUpFailed(String)
    case applicationUnreadable(String), applicationRunning(String), applicationOpened(String)
    public var errorDescription: String? {
        switch self {
        case .unavailable: "Homebrew wasn’t found in /opt/homebrew or /usr/local."
        case .demo: "Homebrew operations are unavailable in Demo."
        case .busy: "Another Homebrew operation is still running."
        case .root: "Homebrew management must run as your regular Mac account."
        case .processUnavailable: "The Homebrew process couldn’t be prepared."
        case .timedOut: "Homebrew took too long and was stopped. Changes already made may remain. Read the inventory again before retrying."
        case .outputLimit: "Homebrew produced more output than ebb can safely read and was stopped. Changes already made may remain."
        case .invalidInventory: "Homebrew returned an unsupported or incomplete inventory. Nothing was scheduled from it."
        case .staleReview: "The reviewed package or Homebrew setup changed. Read the inventory and review again."
        case .unsupportedPackage: "This package can’t be updated here. Pinned, disabled, HEAD and unversioned packages stay unchanged. Casks need reported application locations and a published checksum."
        case .processFailed(let code): "The Homebrew process couldn’t finish (system code \(code))."
        case .commandFailed(let code, let detail): "Homebrew exited with code \(code). Changes already made may remain." + (detail.isEmpty ? "" : "\n\n" + detail)
        case .configuration(let path): "A Homebrew environment file overrides ebb’s operation settings: \(path). Use Homebrew directly or remove the conflicting setting before trying here."
        case .followUpFailed(let detail): "Homebrew finished its operation, but the inventory couldn’t be read again. Read it again before another change.\n\n" + detail
        case .applicationUnreadable(let path): "The application at \(path) couldn’t be checked. Read the inventory again after checking its location and permissions."
        case .applicationRunning(let name): "Close \(name) before updating it, then review the update again."
        case .applicationOpened(let name): "The update was stopped because \(name) opened. Changes already made may remain. Keep the app closed and read the inventory before retrying."
        }
    }
}
