import EbbCore
import Foundation

enum FolderDuplicatePhase {
    case idle
    case searching(FolderDuplicatesRequest, snapshot: FolderDuplicatesState?, previous: FolderDuplicateReady?)
    case cancelling(FolderDuplicateReady?)
    case ready(FolderDuplicateReady)
    case expired(FolderDuplicateReady)
    case stopped(FolderDuplicateReady?)
    case needsSubfolder(String, previous: FolderDuplicateReady?)
    case failed(FolderDuplicateReady?, String)

    var isBusy: Bool {
        switch self { case .searching, .cancelling: true; default: false }
    }
    var displayed: FolderDuplicateReady? {
        switch self {
        case .ready(let ready), .expired(let ready): ready
        case .searching(_, _, let previous), .cancelling(let previous), .stopped(let previous),
             .needsSubfolder(_, let previous), .failed(let previous, _): previous
        case .idle: nil
        }
    }
    func needsSubfolder(at path: String?) -> Bool {
        if case .needsSubfolder(let root, _) = self { return FilePathKey.matches(path, root) }
        return false
    }
    var ready: FolderDuplicateReady? {
        if case .ready(let ready) = self, ready.expires > Date() { return ready }
        return nil
    }
    var snapshot: FolderDuplicatesState? {
        if case .searching(_, let snapshot, _) = self { return snapshot }
        return nil
    }
    var isCancelling: Bool { if case .cancelling = self { return true }; return false }
    var displayState: DuplicatesState {
        let error: String? = if case .failed(_, let message) = self { message } else { nil }
        let stopped = if case .stopped = self { true } else { false }
        return DuplicatesState(running: isBusy, stopped: stopped, progress: snapshot?.content, result: displayed?.result, error: error)
    }
}
