import Foundation

enum PackageSort: String, CaseIterable {
    case size, name, copies
    var title: String { switch self { case .size: "Size"; case .name: "Name"; case .copies: "Copies" } }
}
