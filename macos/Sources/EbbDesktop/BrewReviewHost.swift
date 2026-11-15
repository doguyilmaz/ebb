import SwiftUI

struct BrewReviewHost: ViewModifier {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    init(store: EbbStore) { self.store = store; state = store.brewState }
    func body(content: Content) -> some View {
        content.sheet(item: $state.review) { BrewReviewSheet(store: store, review: $0) }
    }
}
