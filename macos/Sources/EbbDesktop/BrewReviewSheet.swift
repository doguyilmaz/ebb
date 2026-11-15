import EbbRuntime
import SwiftUI

struct BrewReviewSheet: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @StateObject private var activity = AppActivity()
    let review: BrewReview
    init(store: EbbStore, review: BrewReview) { self.store = store; state = store.brewState; self.review = review }
    var body: some View {
        BrewReviewView(review: review, allowed: store.status?.sandboxed == false && !store.working, context: store.section == .apps ? .applications : .packages, running: activity.runningApplications, quit: { activity.requestQuit(applications: review.applications) }) {
            Task { if store.status?.sandboxed == false && !store.working { await state.perform(review) } }
        }
    }
}
