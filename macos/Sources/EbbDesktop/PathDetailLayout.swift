import Foundation

/// Chosen before presentation. Loading, retry and refreshed metadata never resize
/// an open sheet; an unknown target keeps enough room for folder analysis.
enum PathDetailLayout: Sendable, Equatable {
    case file, standard

    var size: CGSize { CGSize(width: self == .file ? 660 : 740, height: self == .file ? 440 : 560) }
}
